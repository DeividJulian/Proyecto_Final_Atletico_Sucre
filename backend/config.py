"""Settings read from environment variables (.env file locally, Render dashboard in production)."""
import hashlib
import logging
import os
import re
from urllib.parse import quote, unquote, urlsplit

from dotenv import load_dotenv

from phones import try_normalize

load_dotenv()

logger = logging.getLogger("atletico.config")


def _csv(value: str | None) -> list[str]:
    return [item.strip().lower() for item in (value or "").split(",") if item.strip()]


# development: local machine (test accounts allowed) | production: Render (strict checks, no test accounts).
# Anything that is not "development" is treated as production, so a missing variable fails safe.
ENVIRONMENT = (os.getenv("ENVIRONMENT") or "production").strip().lower()
IS_DEVELOPMENT = ENVIRONMENT == "development"


def _encode_password(rest: str) -> str:
    """user:password@host/db → the password URL-encoded, so @ # / ? : in it do not break the URL.

    The host is after the LAST "@". Already encoded passwords stay the same (unquote, then quote).
    """
    userinfo, at, hostpart = rest.rpartition("@")
    if not at or ":" not in userinfo:
        return rest
    user, _, password = userinfo.partition(":")
    return f"{user}:{quote(unquote(password), safe='')}@{hostpart}"


def _normalize_database_url(url: str) -> str:
    """Supabase shows postgresql://…; SQLAlchemy needs the psycopg (v3) driver name."""
    # Quotes typed inside the value (set "DATABASE_URL="..."" in CMD) are not part of the URL
    url = url.strip().strip('"').strip("'").strip()
    for prefix in ("postgresql://", "postgres://", "postgresql+psycopg://"):
        if url.startswith(prefix):
            return "postgresql+psycopg://" + _encode_password(url[len(prefix):])
    return url


DATABASE_URL = _normalize_database_url(os.getenv("DATABASE_URL") or "sqlite:///./atletico_sucre.db")

# Signs the session tokens. Without it, the key is derived from DATABASE_URL, which is private and stable
# across restarts (a random one would log everybody out on every Render restart).
SECRET_KEY = os.getenv("SECRET_KEY") or ""
if not SECRET_KEY:
    SECRET_KEY = hashlib.sha256(f"jwt::{DATABASE_URL}".encode()).hexdigest()
    logger.warning("SECRET_KEY no está configurada: se deriva de DATABASE_URL (configúrala en producción)")
TOKEN_HOURS = float(os.getenv("TOKEN_HORAS", "8"))

# The 2 administrators: coaches with is_admin = true, created on startup. Their phones only live in the environment.
MAX_ADMINS = 2


def _phones(value: str | None) -> list[str]:
    phones = []
    for item in _csv(value):
        phone = try_normalize(item)
        if phone is None:
            logger.error("ADMIN_PHONES: '%s' no es un celular colombiano válido; se ignora", item)
        elif phone not in phones:
            phones.append(phone)
    return phones


ADMIN_PHONES = _phones(os.getenv("ADMIN_PHONES"))[:MAX_ADMINS]
# Only for the migration from email to phone: ADMIN_EMAILS[i] (an old admin account) receives ADMIN_PHONES[i]
# and keeps its password. Can be deleted from Render once the admins log in with their phone.
LEGACY_ADMIN_EMAILS = _csv(os.getenv("ADMIN_EMAILS"))[:MAX_ADMINS]
# Initial password of the admin accounts. Required in production. In development, if empty, SEED_PASSWORD is used.
ADMIN_INITIAL_PASSWORD = os.getenv("ADMIN_PASSWORD_INICIAL", "")
# Password of the test accounts created by seed.py (coach and parents). Only used in development.
SEED_PASSWORD = os.getenv("SEED_PASSWORD", "")


class ConfigError(RuntimeError):
    """A required setting is missing; the server must not start."""


def admin_initial_password() -> str:
    """The password new admin accounts get. Never falls back to the test password in production."""
    if ADMIN_INITIAL_PASSWORD:
        return ADMIN_INITIAL_PASSWORD
    if IS_DEVELOPMENT:
        return SEED_PASSWORD
    return ""


def check_production_settings() -> None:
    """Called on startup. In production, missing critical settings stop the server with a clear message."""
    if IS_DEVELOPMENT:
        return
    problems = []
    if ADMIN_PHONES and not ADMIN_INITIAL_PASSWORD:
        problems.append(
            "ADMIN_PASSWORD_INICIAL está vacía. En producción es obligatoria para crear las cuentas de "
            "ADMIN_PHONES (no se usa SEED_PASSWORD). Configúrala en Render → Environment."
        )
    elif ADMIN_INITIAL_PASSWORD and len(ADMIN_INITIAL_PASSWORD) < 10:
        problems.append("ADMIN_PASSWORD_INICIAL debe tener al menos 10 caracteres en producción.")
    if problems:
        raise ConfigError("No se puede iniciar en producción: " + " ".join(problems))

# CORS: only the Vercel domain and the local Angular dev server
LOCAL_ORIGIN = "http://localhost:4200"
FRONTEND_ORIGINS = sorted({LOCAL_ORIGIN, *[o.rstrip("/") for o in _csv(os.getenv("FRONTEND_ORIGIN"))]})

# File storage: local | supabase
STORAGE_BACKEND = os.getenv("STORAGE_BACKEND", "local").strip().lower()
LOCAL_UPLOAD_DIR = os.getenv("LOCAL_UPLOAD_DIR", "uploads")
def _origin(url: str) -> str:
    """https://abc.supabase.co/rest/v1/ → https://abc.supabase.co (a common copy-paste mistake)."""
    parts = urlsplit(url.strip())
    return f"{parts.scheme}://{parts.netloc}" if parts.scheme and parts.netloc else url.strip().rstrip("/")


SUPABASE_URL = _origin(os.getenv("SUPABASE_URL", ""))
SUPABASE_SERVICE_KEY = os.getenv("SUPABASE_SERVICE_KEY", "")
SUPABASE_BUCKET = os.getenv("SUPABASE_BUCKET", "atletico-sucre")
MAX_UPLOAD_MB = float(os.getenv("MAX_UPLOAD_MB", "5"))

# Password recovery verified by WhatsApp (WhatsApp Cloud API webhook; the bot never sends messages).
# All three are needed; without them the platform keeps the temporary password method (admin + wa.me).
WHATSAPP_VERIFY_TOKEN = os.getenv("WHATSAPP_VERIFY_TOKEN", "").strip()
WHATSAPP_APP_SECRET = os.getenv("WHATSAPP_APP_SECRET", "").strip()
WHATSAPP_BOT_NUMBER = re.sub(r"\D", "", os.getenv("WHATSAPP_BOT_NUMBER", ""))


def whatsapp_bot_enabled() -> bool:
    return bool(WHATSAPP_VERIFY_TOKEN and WHATSAPP_APP_SECRET and WHATSAPP_BOT_NUMBER)

"""Password recovery verified by WhatsApp ("verificación inversa"): free, the bot never sends messages.

1. start(phone): creates a 6-digit one-time code (10 minutes) and a random polling id. The page opens
   wa.me/<bot>?text=RECUPERAR <code>, so the user sends the message from their own WhatsApp.
2. The WhatsApp Cloud API calls the webhook with that message. If the code is active and the SENDER is the account's
   phone, the recovery becomes "verified" (WhatsApp proved the user controls that number).
3. The page polls status(id); when verified it receives a one-time reset token (10 minutes) and sets a new password.

Codes, polling ids and tokens are stored only as hashes. Unknown phones get the same answer (it just never verifies),
so the endpoint does not reveal who has an account. The log never shows phones nor codes.
"""
import hashlib
import hmac
import logging
import re
import secrets
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from urllib.parse import quote

from sqlalchemy import select
from sqlalchemy.orm import Session

import config
from models import PasswordRecovery, User
from phones import try_normalize
from repositories import UserRepository
from security import hash_password
from services.errors import BadRequest, NotFound

logger = logging.getLogger("atletico.recovery")

CODE_MINUTES = 10
TOKEN_MINUTES = 10
MAX_FAILED = 5
MESSAGE = re.compile(r"^\s*RECUPERAR\s+(\d{6})\s*$", re.IGNORECASE)

PENDING, VERIFIED, TOKEN_ISSUED, USED, EXPIRED = "pending", "verified", "token_issued", "used", "expired"


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _aware(moment: datetime | None) -> datetime | None:
    if moment is None:
        return None
    return moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)


def _sha(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def _code_hash(code: str) -> str:
    return hmac.new(config.SECRET_KEY.encode(), f"recovery:{code}".encode(), hashlib.sha256).hexdigest()


def verify_signature(raw_body: bytes, header: str | None) -> bool:
    """X-Hub-Signature-256 = "sha256=" + HMAC-SHA256(App Secret, raw body)."""
    if not header or not header.startswith("sha256=") or not config.WHATSAPP_APP_SECRET:
        return False
    expected = hmac.new(config.WHATSAPP_APP_SECRET.encode(), raw_body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, header.removeprefix("sha256="))


@dataclass
class Started:
    request_id: str
    code: str
    whatsapp_url: str
    expires_in: int


@dataclass
class Status:
    status: str
    reset_token: str | None = None


class RecoveryService:
    def __init__(self, session: Session):
        self.session = session
        self.users = UserRepository(session)

    # ---------- 1. the page asks for a code

    def start(self, phone: str) -> Started:
        now = _now()
        user = self.users.get_by_phone(phone)
        account = user if user is not None and user.is_active else None
        # Older pending requests of the same account stop working
        if account is not None:
            for old in self.session.scalars(
                select(PasswordRecovery).where(PasswordRecovery.user_id == account.id, PasswordRecovery.status == PENDING)
            ):
                old.status = EXPIRED
        code = self._unique_code(now)
        request_id = secrets.token_urlsafe(24)
        recovery = PasswordRecovery(
            user_id=account.id if account else None,
            request_hash=_sha(request_id),
            code_hash=_code_hash(code),
            status=PENDING,
            expires_at=now + timedelta(minutes=CODE_MINUTES),
        )
        self.session.add(recovery)
        self.session.commit()
        logger.info("Recovery %s started (%s)", recovery.id, "account" if account else "unknown phone")
        text = quote(f"RECUPERAR {code}")
        return Started(request_id, code, f"https://wa.me/{config.WHATSAPP_BOT_NUMBER}?text={text}", CODE_MINUTES * 60)

    def _unique_code(self, now: datetime) -> str:
        """6 digits not used by another active request (the webhook finds the request by its code)."""
        for _ in range(20):
            code = f"{secrets.randbelow(1_000_000):06d}"
            taken = self.session.scalar(
                select(PasswordRecovery.id).where(
                    PasswordRecovery.code_hash == _code_hash(code),
                    PasswordRecovery.status == PENDING,
                    PasswordRecovery.expires_at > now,
                )
            )
            if taken is None:
                return code
        raise BadRequest("No pudimos generar un código. Intenta de nuevo en un momento.")

    # ---------- 2. WhatsApp tells us who sent "RECUPERAR <code>"

    def handle_message(self, sender: str, text: str) -> bool:
        """Returns True when a recovery was verified. Never raises for bad input (the webhook always answers 200)."""
        match = MESSAGE.match(text or "")
        if not match:
            return False
        now = _now()
        recovery = self.session.scalar(
            select(PasswordRecovery).where(
                PasswordRecovery.code_hash == _code_hash(match.group(1)), PasswordRecovery.status == PENDING
            )
        )
        if recovery is None or _aware(recovery.expires_at) <= now:
            logger.info("Recovery message with an unknown or expired code")
            return False
        user = self.session.get(User, recovery.user_id) if recovery.user_id else None
        sender_phone = try_normalize(sender)
        if user is None or sender_phone is None or not user.phone or not hmac.compare_digest(sender_phone, user.phone):
            recovery.failed_attempts += 1
            if recovery.failed_attempts >= MAX_FAILED:
                recovery.status = EXPIRED
            self.session.commit()
            logger.warning("Recovery %s: the message did not come from the account's phone", recovery.id)
            return False
        recovery.status = VERIFIED
        recovery.verified_at = now
        self.session.commit()
        logger.info("Recovery %s verified by WhatsApp", recovery.id)
        return True

    # ---------- 3. the page polls; once verified it gets a one-time token

    def status(self, request_id: str) -> Status:
        recovery = self._by_request(request_id)
        now = _now()
        if recovery.status == PENDING and _aware(recovery.expires_at) <= now:
            recovery.status = EXPIRED
            self.session.commit()
        if recovery.status == VERIFIED:
            token = secrets.token_urlsafe(32)
            recovery.token_hash = _sha(token)
            recovery.token_expires_at = now + timedelta(minutes=TOKEN_MINUTES)
            recovery.status = TOKEN_ISSUED
            self.session.commit()
            return Status(VERIFIED, token)
        if recovery.status == TOKEN_ISSUED:
            return Status(USED)  # the token was already delivered once
        return Status(recovery.status)

    def reset(self, token: str, new_password: str) -> None:
        invalid = BadRequest("El enlace de recuperación no es válido o ya venció. Empieza de nuevo.")
        recovery = self.session.scalar(select(PasswordRecovery).where(PasswordRecovery.token_hash == _sha(token)))
        if recovery is None or recovery.status != TOKEN_ISSUED or _aware(recovery.token_expires_at) <= _now():
            raise invalid
        user = self.session.get(User, recovery.user_id) if recovery.user_id else None
        if user is None or not user.is_active:
            raise invalid
        user.password_hash = hash_password(new_password)
        user.must_change_password = False
        user.password_changed_at = _now()
        recovery.status = USED
        recovery.used_at = _now()
        self.session.commit()
        logger.info("Recovery %s: password changed", recovery.id)

    def _by_request(self, request_id: str) -> PasswordRecovery:
        recovery = self.session.scalar(select(PasswordRecovery).where(PasswordRecovery.request_hash == _sha(request_id)))
        if recovery is None:
            raise NotFound("Esa solicitud de recuperación no existe.")
        return recovery

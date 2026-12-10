"""Club Atlético Sucre API: application, middlewares and uniform error handling."""
import logging
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from starlette.exceptions import HTTPException as StarletteHTTPException

import config
import models  # noqa: F401  (registers the tables on Base)
from database import Base, SessionLocal, engine
from migrations import apply_migrations
from routers import admin, auth, catalog_routers, coach, parent, public, webhooks
from schemas import ErrorOut, HealthOut
from services.admins import ensure_admins
from services.errors import DomainError
from services.jerseys import JERSEY_TAKEN, is_jersey_conflict

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)-8s | %(name)s | %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
logger = logging.getLogger("atletico.api")


class _SkipHealthAccessLog(logging.Filter):
    """uvicorn's access log: hide the /health visits of the keep-alive monitor."""

    def filter(self, record: logging.LogRecord) -> bool:
        args = record.args if isinstance(record.args, tuple) else ()
        return not any(isinstance(arg, str) and arg.split("?")[0] == "/health" for arg in args)


logging.getLogger("uvicorn.access").addFilter(_SkipHealthAccessLog())


def init_database() -> None:
    try:
        config.check_production_settings()
    except config.ConfigError as error:
        logger.critical("%s", error)
        raise
    logger.info("Starting in %s mode (%s)", config.ENVIRONMENT, engine.dialect.name)
    Base.metadata.create_all(bind=engine)
    apply_migrations(engine)
    with SessionLocal() as session:
        ensure_admins(session)  # the 2 admins from ADMIN_PHONES


@asynccontextmanager
async def lifespan(_app: FastAPI):
    init_database()
    yield


ERROR_TEXT = {
    400: "Solicitud incorrecta (regla de negocio no cumplida)",
    401: "Sin sesión, o token inválido o vencido",
    403: "El rol del usuario no permite esta acción",
    404: "El recurso no existe o no pertenece al usuario",
    409: "Conflicto con los datos actuales (duplicado, ya aprobado, etc.)",
    422: "Datos de entrada inválidos",
    429: "Demasiados intentos; esperar los minutos que indica el mensaje",
    502: "Falló un servicio externo (almacenamiento de archivos)",
}


def errors(*codes: int) -> dict:
    return {code: {"model": ErrorOut, "description": ERROR_TEXT[code]} for code in codes}


app = FastAPI(
    title="Club Atlético Sucre",
    version="0.2.0",
    lifespan=lifespan,
    description=(
        "API de la plataforma del Club Atlético Sucre (Ipiales, Nariño).\n\n"
        "**Cómo probar:** registra un padre en `POST /auth/register` o inicia sesión en `POST /auth/login`, "
        "copia el `access_token` y pégalo en el botón **Authorize**.\n\n"
        "Todos los errores tienen la forma `{\"detail\": \"texto\"}`."
    ),
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=config.FRONTEND_ORIGINS,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)

app.include_router(public.router, responses=errors(404, 422))
app.include_router(auth.router, responses=errors(400, 401, 409, 422, 502))
app.include_router(parent.router, responses=errors(400, 401, 403, 404, 409, 422, 502))
app.include_router(coach.router, responses=errors(400, 401, 403, 404, 422))
app.include_router(admin.router, responses=errors(400, 401, 403, 404, 409, 422, 502))
app.include_router(webhooks.router, responses=errors(401, 403, 404))
for catalog in catalog_routers:
    app.include_router(catalog, responses=errors(401, 403, 404, 409, 422))


# ---------- health: Render's check and the keep-alive monitor (cron-job.org every 10 minutes)

DB_PING_EVERY = 6 * 60 * 60  # seconds
HEALTH_SUMMARY_EVERY = 60 * 60
_health = {"db_checked": 0.0, "hits": 0, "since": time.monotonic()}


def _ping_database_now_and_then() -> None:
    """At most one tiny query every 6 hours: keeps the visit cheap and Supabase from pausing an idle project."""
    now = time.monotonic()
    if now - _health["db_checked"] < DB_PING_EVERY:
        return
    _health["db_checked"] = now
    try:
        with engine.connect() as conn:
            conn.exec_driver_sql("SELECT 1")
    except SQLAlchemyError as error:
        logger.warning("Health: database ping failed: %s", error.__class__.__name__)


@app.api_route("/health", methods=["GET", "HEAD"], response_model=HealthOut, tags=["sistema"],
               summary="Estado del servidor (Render y el monitor que lo mantiene despierto)")
def health() -> HealthOut:
    _ping_database_now_and_then()
    return HealthOut(status="ok")


# ---------- security headers (the API only answers JSON; /docs needs the Swagger assets from its CDN)

SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
    "Cross-Origin-Opener-Policy": "same-origin",
}
DOCS_PATHS = ("/docs", "/redoc", "/openapi.json")
PRIVATE_PATHS = ("/me", "/coach", "/admin", "/auth")


@app.middleware("http")
async def security_headers(request: Request, call_next):
    response = await call_next(request)
    for key, value in SECURITY_HEADERS.items():
        response.headers.setdefault(key, value)
    path = request.url.path
    if not path.startswith(DOCS_PATHS):
        response.headers.setdefault("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'")
    if not config.IS_DEVELOPMENT:
        response.headers.setdefault("Strict-Transport-Security", "max-age=63072000; includeSubDomains")
    if path.startswith(PRIVATE_PATHS):
        response.headers.setdefault("Cache-Control", "no-store")  # personal data must not stay in caches
    return response


# ---------- request log

@app.middleware("http")
async def log_requests(request: Request, call_next):
    started = time.perf_counter()
    
    # Don't read request body in middleware - it breaks multipart and streaming responses
    response = await call_next(request)
    
    if request.url.path == "/health":
        _health["hits"] += 1
        if time.monotonic() - _health["since"] >= HEALTH_SUMMARY_EVERY:
            logger.info("Health: %d visitas en la última hora", _health["hits"])
            _health["hits"], _health["since"] = 0, time.monotonic()
        return response
    logger.info("%s %s -> %s (%.0f ms)", request.method, request.url.path, response.status_code,
                (time.perf_counter() - started) * 1000)
    return response


# ---------- audit log middleware (write operations on admin/coach endpoints)
# Temporarily disabled due to middleware interference with response streaming
# TODO: Re-enable with proper async handling

# WRITE_PATHS = ("/admin/", "/coach/")
# WRITE_METHODS = ("POST", "PUT", "PATCH", "DELETE")
#
# @app.middleware("http")
# async def audit_log(request: Request, call_next):
#     path = request.url.path
#     method = request.method
#     
#     if not (path.startswith(WRITE_PATHS) and method in WRITE_METHODS):
#         return await call_next(request)
#     
#     user = getattr(request.state, "user", None)
#     response = await call_next(request)
#     
#     if 200 <= response.status_code < 400:
#         try:
#             from services.audit import log_audit
#             from services.rate_limit import client_ip
#             from database import SessionLocal
#             
#             with SessionLocal() as session:
#                 log_audit(
#                     session=session,
#                     user=user,
#                     action=f"{method.lower()}_{path.strip('/').replace('/', '_')}",
#                     entity_type=path.split("/")[2] if len(path.split("/")) > 2 else "unknown",
#                     entity_id=None,
#                     old_value=None,
#                     new_value={"path": path, "method": method, "status": response.status_code},
#                     ip_address=client_ip(request),
#                     user_agent=request.headers.get("user-agent"),
#                 )
#                 session.commit()
#         except Exception as exc:
#             logger.warning("Audit log failed: %s", exc)
#     
#     return response


# ---------- uniform errors: always {"detail": "texto en español"}

FIELD_NAMES = {
    "phone": "celular", "password": "contraseña", "new_password": "nueva contraseña", "first_names": "nombres",
    "last_names": "apellidos", "document_number": "número de documento", "document_type": "tipo de documento",
    "phone": "celular", "alt_phone": "otro celular", "address": "dirección", "birth_date": "fecha de nacimiento",
    "sex": "sexo", "school_name": "colegio", "school_shift": "jornada escolar", "eps": "EPS",
    "blood_type": "RH", "emergency_contact_name": "contacto de emergencia",
    "emergency_contact_phone": "celular de emergencia", "relationship_to_player": "parentesco",
    "players": "deportistas", "amount": "valor", "method": "método de pago", "paid_on": "fecha de pago",
    "concept": "concepto", "period_month": "mes", "period_year": "año", "code": "código",
    "jersey_number": "número de camiseta",
}


def _field(loc: tuple) -> str:
    parts = [str(p) for p in loc if p not in ("body", "query", "path", "form")]
    if not parts:
        return ""
    name = FIELD_NAMES.get(parts[-1], parts[-1])
    if "players" in parts and parts[-1] != "players":
        index = next((p for p in parts if p.isdigit()), None)
        return f"{name} (deportista {int(index) + 1})" if index is not None else name
    return name


def _message(error: dict) -> str:
    kind, ctx, field = error.get("type", ""), error.get("ctx") or {}, _field(tuple(error.get("loc", ())))
    if kind == "value_error":
        text = str(error.get("msg", "")).removeprefix("Value error, ")
        # Model-level rules have no field; field rules get the field name in front
        return f"{field[:1].upper()}{field[1:]}: {text}" if field else text
    templates = {
        "missing": "Falta el campo {f}.",
        "string_too_short": "{f}: debe tener al menos {min_length} caracteres.",
        "string_too_long": "{f}: debe tener máximo {max_length} caracteres.",
        "too_short": "{f}: debe tener al menos {min_length} elemento(s).",
        "too_long": "{f}: debe tener máximo {max_length} elementos.",
        "enum": "{f}: valor no permitido (opciones: {expected}).",
        "literal_error": "{f}: valor no permitido (opciones: {expected}).",
        "greater_than": "{f}: debe ser mayor que {gt}.",
        "greater_than_equal": "{f}: debe ser mayor o igual a {ge}.",
        "less_than_equal": "{f}: debe ser menor o igual a {le}.",
        "date_from_datetime_parsing": "{f}: fecha inválida (usa AAAA-MM-DD).",
        "date_parsing": "{f}: fecha inválida (usa AAAA-MM-DD).",
        "int_parsing": "{f}: debe ser un número entero.",
        "string_pattern_mismatch": "{f}: formato inválido.",
        "bool_parsing": "{f}: debe ser verdadero o falso.",
        "json_invalid": "El cuerpo de la solicitud no es un JSON válido.",
    }
    template = templates.get(kind, "{f}: valor inválido.")
    return template.format(f=field or "dato", **{k: v for k, v in ctx.items() if isinstance(v, (str, int, float))})


@app.exception_handler(RequestValidationError)
async def validation_handler(_request: Request, exc: RequestValidationError):
    messages = list(dict.fromkeys(_message(e) for e in exc.errors()))
    return JSONResponse(status_code=422, content={"detail": " ".join(messages[:4])})


@app.exception_handler(DomainError)
async def domain_handler(_request: Request, exc: DomainError):
    retry_after = getattr(exc, "retry_after", None)
    headers = {"Retry-After": str(retry_after)} if retry_after else None
    return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail}, headers=headers)


@app.exception_handler(StarletteHTTPException)
async def http_handler(_request: Request, exc: StarletteHTTPException):
    detail = exc.detail if isinstance(exc.detail, str) else "Error en la solicitud."
    if exc.status_code == 404 and detail == "Not Found":
        detail = "La ruta solicitada no existe."
    elif exc.status_code == 405:
        detail = "Método no permitido en esta ruta."
    return JSONResponse(status_code=exc.status_code, content={"detail": detail}, headers=getattr(exc, "headers", None))


@app.exception_handler(IntegrityError)
async def integrity_handler(_request: Request, exc: IntegrityError):
    logger.warning("Integrity error: %s", exc.orig)
    if is_jersey_conflict(exc):
        return JSONResponse(status_code=409, content={"detail": JERSEY_TAKEN})
    return JSONResponse(
        status_code=409,
        content={"detail": "La operación choca con datos existentes (registro duplicado o en uso por otros datos)."},
    )


@app.exception_handler(SQLAlchemyError)
async def database_handler(_request: Request, exc: SQLAlchemyError):
    logger.exception("Database error: %s", exc)
    return JSONResponse(status_code=500, content={"detail": "Error interno de la base de datos. Intenta de nuevo."})

"""Sign-up (parents only), login by phone (WhatsApp), password change and password recovery.

Recovery without email:
- with the WhatsApp bot configured (WHATSAPP_*): the user proves they control the phone by sending
  "RECUPERAR <code>" to the bot (services/recovery.py, routers/webhooks.py);
- otherwise: the parent writes to the club and an admin generates a temporary password.
"""
from datetime import timezone

from fastapi import APIRouter, Depends, Request, status

import config

from database import get_db
from dependencies import get_auth_service
from models import User
from schemas import (
    ChangePasswordIn,
    LoginIn,
    MessageOut,
    RecoveryMethodsOut,
    RecoveryResetIn,
    RecoveryStartIn,
    RecoveryStartOut,
    RecoveryStatusIn,
    RecoveryStatusOut,
    RegisterIn,
    RegisterOut,
    TokenOut,
    UserOut,
)
from security import create_token, get_current_user
from services.auth import AuthService
from services.errors import DomainError, NotFound
from services.rate_limit import (
    LOGIN_BY_IP,
    LOGIN_BY_PHONE,
    RECOVERY_RESET_BY_IP,
    RECOVERY_START_BY_IP,
    RECOVERY_START_BY_PHONE,
    RECOVERY_STATUS_BY_IP,
    REGISTER_BY_IP,
    client_ip,
    limiter,
)
from services.recovery import RecoveryService
from services.presenters import guardian_out, player_out, user_out

router = APIRouter(prefix="/auth", tags=["autenticación"])


@router.post(
    "/register",
    response_model=RegisterOut,
    status_code=status.HTTP_201_CREATED,
    summary="Registro del padre de familia con uno o varios hijos",
    description=(
        "Crea la cuenta del acudiente, su perfil, sus hijos (inscripción **pendiente** hasta que un admin la "
        "apruebe) y las autorizaciones de datos. Todo en una sola transacción. Devuelve el token de sesión."
    ),
)
def register(data: RegisterIn, request: Request, service: AuthService = Depends(get_auth_service)):
    ip = client_ip(request)
    limiter.check("Se hicieron demasiados registros desde esta conexión.", (REGISTER_BY_IP, ip))
    user, guardian, players = service.register_parent(data, ip_address=ip, user_agent=request.headers.get("user-agent"))
    limiter.hit(REGISTER_BY_IP, ip)
    return RegisterOut(
        access_token=create_token(user),
        user=user_out(user),
        guardian=guardian_out(guardian),
        players=[player_out(p) for p in players],
    )


@router.post(
    "/login",
    response_model=TokenOut,
    summary="Iniciar sesión (cualquier rol)",
    description=(
        "Ingreso con el celular (WhatsApp) y la contraseña. Tras 5 intentos fallidos con el mismo celular "
        "(o 20 desde la misma IP) en 15 minutos responde 429."
    ),
    responses={429: {"description": "Demasiados intentos fallidos; esperar los minutos indicados"}},
)
def login(data: LoginIn, request: Request, service: AuthService = Depends(get_auth_service)):
    phone, ip = data.phone, client_ip(request)
    _lift_lockout_after_password_change(service, phone)
    limiter.check("Demasiados intentos fallidos de inicio de sesión.", (LOGIN_BY_PHONE, phone), (LOGIN_BY_IP, ip))
    try:
        user = service.login(phone, data.password)
    except DomainError:
        limiter.hit(LOGIN_BY_PHONE, phone)
        limiter.hit(LOGIN_BY_IP, ip)
        raise
    limiter.reset(LOGIN_BY_PHONE, phone)
    return TokenOut(access_token=create_token(user), user=user_out(user))


def _lift_lockout_after_password_change(service: AuthService, phone: str) -> None:
    """If the password was changed after the lock-out started (temporary password, emergency script, own change),
    the old failed attempts no longer count for that phone."""
    started = limiter.first_hit(LOGIN_BY_PHONE, phone)
    if started is None:
        return
    user = service.users.get_by_phone(phone)
    changed = user.password_changed_at if user else None
    if changed is not None:
        changed = changed if changed.tzinfo else changed.replace(tzinfo=timezone.utc)
        if changed.timestamp() > started:
            limiter.reset(LOGIN_BY_PHONE, phone)


@router.get("/me", response_model=UserOut, summary="Usuario de la sesión actual")
def me(user: User = Depends(get_current_user)):
    return user_out(user)


@router.post("/password/change", response_model=MessageOut, summary="Cambiar la contraseña (con sesión)")
def change_password(
    data: ChangePasswordIn, user: User = Depends(get_current_user), service: AuthService = Depends(get_auth_service)
):
    service.change_password(user, data)
    return MessageOut(detail="Contraseña actualizada.")


# ---------- password recovery verified by WhatsApp

def _recovery(db=Depends(get_db)) -> RecoveryService:
    return RecoveryService(db)


@router.get("/password/methods", response_model=RecoveryMethodsOut, summary="Métodos de recuperación disponibles")
def recovery_methods():
    return RecoveryMethodsOut(whatsapp_bot=config.whatsapp_bot_enabled())


@router.post(
    "/password/whatsapp-start",
    response_model=RecoveryStartOut,
    summary="Pedir un código para verificar por WhatsApp",
    description=(
        "Devuelve un código de 6 dígitos (10 minutos, un solo uso) y el enlace wa.me del bot con "
        "'RECUPERAR <código>'. La respuesta es igual aunque el celular no tenga cuenta. 3 por celular y 10 por IP "
        "por hora. 404 si el bot no está configurado (se usa la clave temporal del admin)."
    ),
    responses={404: {"description": "Verificación por WhatsApp no configurada"}, 429: {"description": "Demasiadas solicitudes"}},
)
def recovery_start(data: RecoveryStartIn, request: Request, service: RecoveryService = Depends(_recovery)):
    if not config.whatsapp_bot_enabled():
        raise NotFound("La verificación por WhatsApp no está activa. Escríbenos al WhatsApp del club.")
    ip = client_ip(request)
    limiter.check("Ya pediste varios códigos.", (RECOVERY_START_BY_PHONE, data.phone), (RECOVERY_START_BY_IP, ip))
    limiter.hit(RECOVERY_START_BY_PHONE, data.phone)
    limiter.hit(RECOVERY_START_BY_IP, ip)
    started = service.start(data.phone)
    return RecoveryStartOut(**started.__dict__)


@router.post(
    "/password/whatsapp-status",
    response_model=RecoveryStatusOut,
    summary="Estado de la verificación (la web consulta cada 3 s)",
    description=(
        "Cuando WhatsApp confirma el mensaje responde status=verified y, solo esa vez, un token para la nueva clave. "
        "Es POST para que el identificador no quede en la URL ni en los logs de acceso."
    ),
)
def recovery_status(data: RecoveryStatusIn, request: Request, service: RecoveryService = Depends(_recovery)):
    ip = client_ip(request)
    limiter.check("Demasiadas consultas.", (RECOVERY_STATUS_BY_IP, ip))
    limiter.hit(RECOVERY_STATUS_BY_IP, ip)
    result = service.status(data.request_id)
    return RecoveryStatusOut(status=result.status, reset_token=result.reset_token)


@router.post("/password/whatsapp-reset", response_model=MessageOut, summary="Nueva contraseña con el token de un solo uso")
def recovery_reset(data: RecoveryResetIn, request: Request, service: RecoveryService = Depends(_recovery)):
    ip = client_ip(request)
    limiter.check("Demasiados intentos.", (RECOVERY_RESET_BY_IP, ip))
    try:
        service.reset(data.reset_token, data.new_password)
    except DomainError:
        limiter.hit(RECOVERY_RESET_BY_IP, ip)
        raise
    return MessageOut(detail="Contraseña actualizada. Ya puedes ingresar con tu celular.")

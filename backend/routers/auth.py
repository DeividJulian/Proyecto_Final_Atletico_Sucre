"""Sign-up (parents only), login by phone (WhatsApp) and password change.

There is no password recovery by email: the parent writes to the club by WhatsApp and an admin generates a
temporary password (POST /admin/users/{id}/temporary-password).
"""
from datetime import timezone

from fastapi import APIRouter, Depends, Request, status

from dependencies import get_auth_service
from models import User
from schemas import ChangePasswordIn, LoginIn, MessageOut, RegisterIn, RegisterOut, TokenOut, UserOut
from security import create_token, get_current_user
from services.auth import AuthService
from services.errors import DomainError
from services.rate_limit import LOGIN_BY_IP, LOGIN_BY_PHONE, REGISTER_BY_IP, client_ip, limiter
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

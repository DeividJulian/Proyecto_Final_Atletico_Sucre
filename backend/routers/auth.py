"""Sign-up (parents only), login and password management."""
from fastapi import APIRouter, Depends, Request, status

from dependencies import get_auth_service
from models import User
from schemas import (
    ChangePasswordIn,
    ForgotPasswordIn,
    LoginIn,
    MessageOut,
    RegisterIn,
    RegisterOut,
    ResetPasswordIn,
    TokenOut,
    UserOut,
)
from security import create_token, get_current_user
from services.auth import GENERIC_RESET_ANSWER, AuthService
from services.errors import DomainError
from services.rate_limit import (
    FORGOT_BY_EMAIL,
    FORGOT_BY_IP,
    LOGIN_BY_EMAIL,
    LOGIN_BY_IP,
    REGISTER_BY_IP,
    RESET_BY_IP,
    client_ip,
    limiter,
)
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
    description="Tras 5 intentos fallidos con el mismo correo (o 20 desde la misma IP) en 15 minutos responde 429.",
    responses={429: {"description": "Demasiados intentos fallidos; esperar los minutos indicados"}},
)
def login(data: LoginIn, request: Request, service: AuthService = Depends(get_auth_service)):
    email, ip = data.email.lower(), client_ip(request)
    limiter.check("Demasiados intentos fallidos de inicio de sesión.", (LOGIN_BY_EMAIL, email), (LOGIN_BY_IP, ip))
    try:
        user = service.login(data.email, data.password)
    except DomainError:
        limiter.hit(LOGIN_BY_EMAIL, email)
        limiter.hit(LOGIN_BY_IP, ip)
        raise
    limiter.reset(LOGIN_BY_EMAIL, email)
    return TokenOut(access_token=create_token(user), user=user_out(user))


@router.get("/me", response_model=UserOut, summary="Usuario de la sesión actual")
def me(user: User = Depends(get_current_user)):
    return user_out(user)


@router.post("/password/change", response_model=MessageOut, summary="Cambiar la contraseña (con sesión)")
def change_password(
    data: ChangePasswordIn, user: User = Depends(get_current_user), service: AuthService = Depends(get_auth_service)
):
    service.change_password(user, data)
    return MessageOut(detail="Contraseña actualizada.")


@router.post(
    "/password/forgot",
    response_model=MessageOut,
    summary="Pedir un código para restablecer la contraseña",
    description="Máximo 3 solicitudes por correo y 10 por IP en una hora; después responde 429.",
    responses={429: {"description": "Demasiadas solicitudes; esperar los minutos indicados"}},
)
def forgot_password(data: ForgotPasswordIn, request: Request, service: AuthService = Depends(get_auth_service)):
    email, ip = data.email.lower(), client_ip(request)
    limiter.check("Ya pediste varios códigos.", (FORGOT_BY_EMAIL, email), (FORGOT_BY_IP, ip))
    limiter.hit(FORGOT_BY_EMAIL, email)
    limiter.hit(FORGOT_BY_IP, ip)
    service.request_password_reset(data.email)
    return MessageOut(detail=GENERIC_RESET_ANSWER)


@router.post("/password/reset", response_model=MessageOut, summary="Restablecer la contraseña con el código")
def reset_password(data: ResetPasswordIn, request: Request, service: AuthService = Depends(get_auth_service)):
    ip = client_ip(request)
    limiter.check("Demasiados intentos con códigos de recuperación.", (RESET_BY_IP, ip))
    try:
        service.reset_password(data.email, data.code, data.new_password)
    except DomainError:
        limiter.hit(RESET_BY_IP, ip)
        raise
    return MessageOut(detail="Contraseña restablecida. Ya puedes iniciar sesión.")

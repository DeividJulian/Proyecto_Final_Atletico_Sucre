"""Account help without email: the admin generates a temporary password and sends it by WhatsApp."""
import logging
from datetime import datetime, timezone

from sqlalchemy.orm import Session

from models import User
from repositories import UserRepository
from schemas import TemporaryPasswordOut
from security import hash_password
from services.errors import BadRequest, Conflict, NotFound
from services.messages import temporary_password, whatsapp_link

logger = logging.getLogger("atletico.accounts")


class AccountService:
    def __init__(self, session: Session):
        self.session = session
        self.users = UserRepository(session)

    def temporary_password(self, admin: User, user_id: int) -> TemporaryPasswordOut:
        user = self.users.get(user_id)
        if user is None:
            raise NotFound("No encontramos esa cuenta.")
        if user.id == admin.id:
            raise BadRequest("Para tu propia cuenta usa \"Cambiar contraseña\".")
        if not user.phone:
            raise Conflict("Esta cuenta no tiene celular. Escríbelo primero (Profesores → Celular de la cuenta).")
        if not user.is_active:
            raise Conflict("La cuenta está desactivada. Actívala antes de generar una clave.")
        from datetime import timedelta
        
        generated = temporary_password()
        user.password_hash = hash_password(generated.password)
        user.must_change_password = True
        user.password_changed_at = datetime.now(timezone.utc)
        # Temporary password expires in 24 hours
        user.password_expires_at = datetime.now(timezone.utc) + timedelta(hours=24)
        self.session.commit()
        logger.info("Admin %s generated a temporary password for user %s (expires in 24h)", admin.id, user.id)
        return TemporaryPasswordOut(
            password=generated.password, phone=user.phone, whatsapp_url=whatsapp_link(user.phone, generated.text)
        )

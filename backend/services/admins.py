"""The 2 administrators: coaches with is_admin = true, created on startup from ADMIN_PHONES.

There is no endpoint to promote someone to admin: the only way is the environment variable, and never
more than config.MAX_ADMINS accounts keep the flag.

Migration from email: if ADMIN_EMAILS still lists the old admin accounts, ADMIN_EMAILS[i] receives ADMIN_PHONES[i]
(same account, same password). While ADMIN_PHONES is empty nothing changes, so a deploy before updating the
variables in Render never removes the current admins.
"""
import logging

from sqlalchemy.orm import Session

import config
from enums import Role
from models import Coach, User
from repositories import CoachRepository, UserRepository
from security import UNUSABLE_PASSWORD, hash_password

logger = logging.getLogger("atletico.admins")


def _masked(phone: str) -> str:
    return f"{phone[:6]}****{phone[-2:]}"


def ensure_admins(session: Session) -> list[User]:
    users = UserRepository(session)
    coaches = CoachRepository(session)
    config.check_production_settings()
    wanted = config.ADMIN_PHONES[: config.MAX_ADMINS]
    if not wanted:
        logger.warning("ADMIN_PHONES está vacía: se conservan los administradores actuales sin cambios")
        return list(users.admins())
    password = config.admin_initial_password()

    admins: list[User] = []
    for index, phone in enumerate(wanted):
        user = users.get_by_phone(phone)
        if user is None:
            user = _legacy_admin(users, index)
            if user is not None:
                user.phone = phone
                logger.info("Old admin account linked to phone %s (keeps its password)", _masked(phone))
        if user is None:
            user = users.add(
                User(
                    phone=phone,
                    password_hash=hash_password(password) if password else UNUSABLE_PASSWORD,
                    role=Role.COACH,
                    is_admin=True,
                    must_change_password=True,
                )
            )
            logger.info("Admin account created: %s", _masked(phone))
        elif user.role != Role.COACH:
            logger.error("%s is a parent account and can not be an admin; skipped", _masked(phone))
            continue
        user.is_admin = True
        user.is_active = True
        session.flush()
        if coaches.get_by_user(user.id) is None:
            # Placeholder profile; the admin edits the name from the panel
            coaches.add(Coach(user_id=user.id, full_name="Administrador", role_title="Administrador", is_public=False))
        admins.append(user)

    # Accounts that are no longer in ADMIN_PHONES lose the flag (stay as regular coaches)
    keep = {admin.id for admin in admins}
    for admin in users.admins():
        if admin.id not in keep:
            admin.is_admin = False
            logger.info("Admin flag removed from user %s (not in ADMIN_PHONES)", admin.id)

    session.commit()
    return admins


def _legacy_admin(users: UserRepository, index: int) -> User | None:
    """The old admin account (created with ADMIN_EMAILS) in the same position, if it still has no phone."""
    if index >= len(config.LEGACY_ADMIN_EMAILS):
        return None
    user = users.get_by_email(config.LEGACY_ADMIN_EMAILS[index])
    if user is None or user.phone is not None or user.role != Role.COACH:
        return None
    return user

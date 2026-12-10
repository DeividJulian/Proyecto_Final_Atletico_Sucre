"""Use cases of the account: parent sign-up, login and password management."""
import logging
from datetime import date, datetime, timezone

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from enums import ConsentType, EnrollmentStatus, Role
from models import DataConsent, Guardian, Player, User
from phones import normalize_phone
from repositories import (
    CategoryRepository,
    ConsentRepository,
    GuardianRepository,
    PlayerRepository,
    SettingsRepository,
    UserRepository,
)
from schemas import ChangePasswordIn, PlayerIn, RegisterIn
from security import hash_password, verify_password
from services.category_strategy import CategoryStrategy
from services.errors import BadRequest, Conflict, Unauthorized
from services.jerseys import JERSEY_TAKEN, JerseyService, commit_or_conflict, is_jersey_conflict

logger = logging.getLogger("atletico.auth")

INVALID_LOGIN = "Celular o contraseña incorrectos."


def _now() -> datetime:
    return datetime.now(timezone.utc)


class PlayerFactory:
    """Builds a Player from the registration data: category by Strategy, fee from the club settings."""

    def __init__(self, session: Session, strategy: CategoryStrategy):
        self.players = PlayerRepository(session)
        self.categories = CategoryRepository(session)
        self.settings = SettingsRepository(session)
        self.strategy = strategy

    def build(self, data: PlayerIn, guardian: Guardian, siblings_before: int) -> Player:
        if self.players.get_by_document(data.document_number):
            raise Conflict(f"Ya hay un deportista registrado con el documento {data.document_number}.")
        category = self.strategy.assign(data.birth_date, data.sex, self.categories.list_active())
        if category is None:
            raise BadRequest(
                f"No hay una categoría para deportistas nacidos en {data.birth_date.year}. "
                "Escríbenos por WhatsApp para revisar el caso."
            )
        JerseyService(self.players.session).ensure_free(category, data.jersey_number)
        settings = self.settings.get_or_create()
        fee = settings.monthly_fee
        if siblings_before > 0 and settings.sibling_discount_percent:
            fee = round(fee * (100 - settings.sibling_discount_percent) / 100)
        return Player(
            guardian=guardian,
            category=category,
            monthly_fee=fee,
            enrollment_status=EnrollmentStatus.PENDING,
            enrolled_at=date.today(),
            **data.model_dump(),
        )


class AuthService:
    def __init__(self, session: Session, strategy: CategoryStrategy):
        self.session = session
        self.users = UserRepository(session)
        self.guardians = GuardianRepository(session)
        self.consents = ConsentRepository(session)
        self.settings = SettingsRepository(session)
        self.player_factory = PlayerFactory(session, strategy)

    # ---------- sign-up (one transaction: account + guardian + children + consents)

    def register_parent(self, data: RegisterIn, ip_address: str | None, user_agent: str | None) -> tuple[User, Guardian, list[Player]]:
        phone = normalize_phone(data.guardian.phone)
        if self.users.get_by_phone(phone):
            raise Conflict(
                "Ya existe una cuenta con ese celular. Inicia sesión, o escríbenos por WhatsApp si olvidaste la contraseña."
            )
        if self.guardians.get_by_document(data.guardian.document_number):
            raise Conflict("Ya hay un acudiente registrado con ese número de documento.")

        try:
            user = self.users.add(User(phone=phone, password_hash=hash_password(data.password), role=Role.PARENT))
            guardian = self.guardians.add(Guardian(user=user, **data.guardian.model_dump()))
            players = []
            chosen: dict[tuple[int, int], str] = {}  # (category, number) → first child that took it
            for index, player_data in enumerate(data.players):
                player = self.player_factory.build(player_data, guardian, siblings_before=index)
                if player.jersey_number is not None:
                    key = (player.category.id, player.jersey_number)
                    if key in chosen:
                        raise Conflict(
                            f"{chosen[key]} y {player.first_names} están en {player.category.name}: no pueden tener el "
                            f"mismo número ({player.jersey_number}). Elige otro para uno de ellos."
                        )
                    chosen[key] = player.first_names
                self.session.add(player)
                players.append(player)

            version = self.settings.get_or_create().data_policy_version
            for consent_type, accepted in (
                (ConsentType.DATA_PROCESSING, data.accept_data_policy),
                (ConsentType.IMAGE_USE, data.accept_image_use),
            ):
                self.consents.add(
                    DataConsent(
                        guardian=guardian,
                        consent_type=consent_type,
                        policy_version=version,
                        accepted=accepted,
                        ip_address=(ip_address or "")[:64] or None,
                        user_agent=(user_agent or "")[:300] or None,
                    )
                )
            commit_or_conflict(self.session)
        except IntegrityError as error:
            # Another family took the same number between the check and the save (partial unique index)
            self.session.rollback()
            if is_jersey_conflict(error):
                raise Conflict(JERSEY_TAKEN) from error
            raise
        except Exception:
            self.session.rollback()
            raise
        logger.info("New parent (user %s) registered %d player(s)", user.id, len(players))
        return user, guardian, players

    # ---------- login

    def login(self, phone: str, password: str) -> User:
        """phone already normalized (+57XXXXXXXXXX) by the schema."""
        user = self.users.get_by_phone(phone)
        if user is None or not verify_password(password, user.password_hash):
            raise Unauthorized(INVALID_LOGIN)
        if not user.is_active:
            raise Unauthorized("Tu cuenta está desactivada. Comunícate con el club.")
        # Check if temporary password has expired (handle naive datetimes from SQLite)
        if user.password_expires_at is not None:
            expires_at = user.password_expires_at
            if expires_at.tzinfo is None:
                expires_at = expires_at.replace(tzinfo=timezone.utc)
            if expires_at < _now():
                raise Unauthorized("Clave temporal expirada, pide una nueva al admin.")
        user.last_login_at = _now()
        self.session.commit()
        return user

    def change_password(self, user: User, data: ChangePasswordIn) -> None:
        if not verify_password(data.current_password, user.password_hash):
            raise BadRequest("La contraseña actual no es correcta.")
        user.password_hash = hash_password(data.new_password)
        user.must_change_password = False
        user.password_changed_at = _now()
        user.password_expires_at = None  # Clear temporary password expiration
        self.session.commit()

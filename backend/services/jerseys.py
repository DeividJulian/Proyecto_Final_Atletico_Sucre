"""Jersey numbers: 1 to 100, unique per category among active players (pending or approved).

The rule lives in two places that agree:
- this service checks it before saving (clear message, list of free numbers);
- a partial unique index in the database (uq_players_category_jersey_active) stops two families that pick the
  same number at the same time: the second commit fails and becomes the same 409 message.
Rejected or inactive players do not hold their number.
"""
from collections.abc import Iterable
from datetime import date

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from enums import EnrollmentStatus
from models import Category, Player
from repositories import CategoryRepository
from services.category_strategy import CategoryStrategy
from services.errors import Conflict

JERSEY_MIN = 1
JERSEY_MAX = 100
ACTIVE_STATUSES = (EnrollmentStatus.PENDING, EnrollmentStatus.APPROVED)
JERSEY_TAKEN = "Ese número ya no está disponible, elige otro."
JERSEY_INDEX = "uq_players_category_jersey_active"


def jersey_taken(number: int, category_name: str | None = None) -> Conflict:
    where = f" en {category_name}" if category_name else ""
    return Conflict(f"El número {number} ya no está disponible{where}, elige otro.")


def is_jersey_conflict(error: IntegrityError) -> bool:
    """The partial unique index failed (PostgreSQL names it; SQLite names the columns)."""
    text = str(error.orig)
    return JERSEY_INDEX in text or "players.category_id, players.jersey_number" in text


def commit_or_conflict(session: Session) -> None:
    """Commit; if another family took the same number a moment before, answer 409 with the clear message."""
    try:
        session.commit()
    except IntegrityError as error:
        session.rollback()
        if is_jersey_conflict(error):
            raise Conflict(JERSEY_TAKEN) from error
        raise


class JerseyService:
    def __init__(self, session: Session, strategy: CategoryStrategy | None = None):
        self.session = session
        self.categories = CategoryRepository(session)
        self.strategy = strategy

    def taken(self, category_id: int, exclude_player_id: int | None = None) -> set[int]:
        """Numbers saved in the database (unsaved changes of the current request are not flushed first, so the
        check never trips the unique index itself)."""
        statement = select(Player.jersey_number).where(
            Player.category_id == category_id,
            Player.jersey_number.is_not(None),
            Player.enrollment_status.in_([s.value for s in ACTIVE_STATUSES]),
        )
        if exclude_player_id is not None:
            statement = statement.where(Player.id != exclude_player_id)
        with self.session.no_autoflush:
            return {number for number in self.session.scalars(statement) if number is not None}

    def available(self, category_id: int, also_reserved: Iterable[int] = ()) -> list[int]:
        busy = self.taken(category_id) | set(also_reserved)
        return [n for n in range(JERSEY_MIN, JERSEY_MAX + 1) if n not in busy]

    def ensure_free(self, category: Category | None, number: int | None, exclude_player_id: int | None = None) -> None:
        if number is None or category is None:
            return
        if number in self.taken(category.id, exclude_player_id):
            raise jersey_taken(number, category.name)

    def estimate_category(self, birth_date: date, sex: str) -> Category | None:
        """Same rule as the sign-up (Strategy): the category the child would get."""
        if self.strategy is None:
            raise RuntimeError("JerseyService needs the category strategy to estimate a category")
        return self.strategy.assign(birth_date, sex, self.categories.list_active())

    def check_player(self, player: Player) -> None:
        """Before saving a player whose category, status or number changed."""
        if player.jersey_number is None or player.enrollment_status not in ACTIVE_STATUSES:
            return
        self.ensure_free(player.category, player.jersey_number, exclude_player_id=player.id)

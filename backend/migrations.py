"""Small schema migrations (same approach as Horarios y Aulas) and Supabase hardening.

Base.metadata.create_all() only creates tables that do not exist yet; it never adds columns to an existing
table. Columns added to a model after its table exists in Supabase are listed here and added on startup.
Every step checks first, so running it many times is safe.
"""
import logging

from sqlalchemy import inspect, text
from sqlalchemy.engine import Engine

from database import Base
from phones import try_normalize

logger = logging.getLogger("atletico.migrations")

# (table, column, SQL type and default). Defaults keep the old rows valid.
NEW_COLUMNS: list[tuple[str, str, str]] = [
    # Login by WhatsApp number instead of email
    ("users", "phone", "VARCHAR(16)"),
    ("users", "password_changed_at", "TIMESTAMP WITH TIME ZONE"),
    ("club_settings", "template_upcoming", "TEXT"),
    ("club_settings", "template_overdue", "TEXT"),
    ("club_settings", "template_rejected_payment", "TEXT"),
    ("club_settings", "template_enrollment_approved", "TEXT"),
    ("club_settings", "template_enrollment_rejected", "TEXT"),
    # Gallery photos uploaded from the app
    ("gallery_items", "storage_key", "VARCHAR(300)"),
]


def apply_migrations(engine: Engine) -> None:
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    for table, column, definition in NEW_COLUMNS:
        if table not in tables:
            continue
        existing = {c["name"] for c in inspector.get_columns(table)}
        if column in existing:
            continue
        with engine.begin() as conn:
            conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {column} {definition}"))
        logger.info("Added column %s.%s", table, column)

    if "users" in tables:
        migrate_login_to_phone(engine)
    if "players" in tables:
        migrate_jersey_numbers(engine)
    if engine.dialect.name == "postgresql":
        enable_row_level_security(engine)


def migrate_jersey_numbers(engine: Engine) -> None:
    """Jersey 1-100 and unique per category among active players.

    Old rows could repeat a number in a category (before this rule): the oldest player keeps it and the others are
    left without number (the coach or the admin assigns a free one). Then the partial unique index is created.
    """
    active = "jersey_number IS NOT NULL AND enrollment_status IN ('pending', 'approved')"
    with engine.begin() as conn:
        if engine.dialect.name == "postgresql":
            conn.execute(text("ALTER TABLE players DROP CONSTRAINT IF EXISTS ck_players_jersey"))
            conn.execute(text(
                "ALTER TABLE players ADD CONSTRAINT ck_players_jersey "
                "CHECK (jersey_number IS NULL OR (jersey_number BETWEEN 1 AND 100))"
            ))
        rows = conn.execute(text(
            f"SELECT id, category_id, jersey_number FROM players WHERE {active} AND category_id IS NOT NULL ORDER BY id"
        )).all()
        seen: set[tuple[int, int]] = set()
        for player_id, category_id, number in rows:
            if (category_id, number) in seen:
                conn.execute(text("UPDATE players SET jersey_number = NULL WHERE id = :id"), {"id": player_id})
                logger.warning("Player %s: repeated jersey %s in category %s removed", player_id, number, category_id)
            else:
                seen.add((category_id, number))
        conn.execute(text(
            "CREATE UNIQUE INDEX IF NOT EXISTS uq_players_category_jersey_active "
            f"ON players (category_id, jersey_number) WHERE {active}"
        ))


def migrate_login_to_phone(engine: Engine) -> None:
    """Email → phone without losing data: email becomes optional, parents get their guardian's phone as login.

    Admins get their phone from ADMIN_PHONES (services/admins.py). Coaches without phone keep their account but can
    not log in until an admin writes their phone in "Profesores".
    """
    with engine.begin() as conn:
        if engine.dialect.name == "postgresql":
            conn.execute(text("ALTER TABLE users ALTER COLUMN email DROP NOT NULL"))
            conn.execute(text("CREATE UNIQUE INDEX IF NOT EXISTS ix_users_phone ON users (phone)"))
            conn.execute(text("DROP TABLE IF EXISTS one_time_codes"))
        else:
            email = next(c for c in inspect(conn).get_columns("users") if c["name"] == "email")
            if not email["nullable"]:
                raise RuntimeError(
                    "La base SQLite local es de antes del login por celular. Bórrala y vuelve a crearla (CMD): "
                    "del atletico_sucre.db  y luego  python seed.py"
                )

        taken = {row[0] for row in conn.execute(text("SELECT phone FROM users WHERE phone IS NOT NULL"))}
        pending = conn.execute(text(
            "SELECT u.id, g.phone FROM users u JOIN guardians g ON g.user_id = u.id WHERE u.phone IS NULL"
        )).all()
        for user_id, guardian_phone in pending:
            phone = try_normalize(guardian_phone)
            if phone is None or phone in taken:
                logger.warning("User %s: no se pudo asignar el celular del acudiente (inválido o repetido)", user_id)
                continue
            conn.execute(text("UPDATE users SET phone = :phone WHERE id = :id"), {"phone": phone, "id": user_id})
            taken.add(phone)
            logger.info("User %s now logs in with the guardian's phone", user_id)


def enable_row_level_security(engine: Engine) -> None:
    """Supabase publishes every table of the "public" schema through its Data API (PostgREST) with the anon key.

    This API never uses that, so RLS is turned on with NO policies: the anon/authenticated roles of the Data API
    get nothing, while the backend's connection (the table owner, "postgres") is not affected by RLS.
    """
    with engine.begin() as conn:
        for table in Base.metadata.sorted_tables:
            enabled = conn.execute(
                text("SELECT relrowsecurity FROM pg_class WHERE oid = to_regclass(:name)"),
                {"name": f"public.{table.name}"},
            ).scalar()
            if enabled is False:
                conn.execute(text(f'ALTER TABLE public."{table.name}" ENABLE ROW LEVEL SECURITY'))
                logger.info("RLS enabled on %s", table.name)

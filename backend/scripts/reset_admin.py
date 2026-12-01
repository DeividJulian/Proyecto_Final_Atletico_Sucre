"""Emergency access for an administrator (run from the PC, against production if needed).

    cd backend
    .venv\\Scripts\\activate
    set "DATABASE_URL=postgresql://...pooler.supabase.com:5432/postgres"
    python -m scripts.reset_admin

It asks for the phone and the new password (hidden), links the phone to the admin account, makes it admin and active,
and saves the password change date: the next login lifts the attempt lock-out of that phone (see routers/auth.py).
It never runs the seed nor ensure_admins; it only adds missing columns (the same safe migration Render runs).
"""
import getpass
import os
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from urllib.parse import urlsplit


def _check_database_url() -> None:
    """Before loading anything: explain a wrong DATABASE_URL in Spanish instead of a long traceback."""
    url = os.getenv("DATABASE_URL", "").strip().strip('"').strip("'").strip()
    problems = []
    if not url:
        problems.append("No hay DATABASE_URL en esta ventana de CMD (se usaría la base local).")
    elif not url.startswith(("postgresql://", "postgres://", "postgresql+psycopg://", "sqlite:")):
        problems.append("La DATABASE_URL debe empezar por postgresql:// (cópiala completa de Supabase).")
    elif any(mark in url for mark in ("[YOUR-PASSWORD]", "PEGA_AQUI", "TU_REF", "TU_CLAVE", "TU_REGION")):
        problems.append("La DATABASE_URL todavía tiene un texto del ejemplo ([YOUR-PASSWORD], PEGA_AQUI, TU_…).")
    elif url.startswith("postgres") and ("@" not in url or ".pooler.supabase.com" not in url):
        problems.append("Usa la URL del Session pooler de Supabase (termina en .pooler.supabase.com:5432/postgres).")
    if problems:
        print("\n".join(problems))
        print('Ejemplo: set "DATABASE_URL=postgresql://postgres.abcd1234:TuClave@aws-0-us-east-2.pooler.supabase.com:5432/postgres"')
        sys.exit(1)


if __name__ == "__main__":
    _check_database_url()

from pydantic import TypeAdapter, ValidationError  # noqa: E402
from sqlalchemy import select  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

import config  # noqa: E402
from enums import Role  # noqa: E402
from models import Coach, Guardian, User  # noqa: E402
from phones import normalize_phone  # noqa: E402
from repositories import UserRepository  # noqa: E402
from schemas import Password  # noqa: E402
from security import hash_password  # noqa: E402


class ResetError(Exception):
    """A situation the script explains instead of guessing."""


@dataclass
class Candidate:
    user: User
    label: str


def admin_candidates(session: Session) -> list[Candidate]:
    """Coach accounts that are (or were) administrators: is_admin, or the placeholder profile "Administrador"."""
    users = session.scalars(select(User).where(User.role == Role.COACH).order_by(User.id)).all()
    result = []
    for user in users:
        coach = session.scalar(select(Coach).where(Coach.user_id == user.id))
        was_admin = coach is not None and coach.role_title == "Administrador"
        if user.is_admin or was_admin:
            email = f" · correo antiguo {user.email}" if user.email else ""
            result.append(Candidate(user, f"usuario {user.id} · celular {user.phone or 'sin celular'} · "
                                          f"{'ADMIN' if user.is_admin else 'ya no es admin'}{email}"))
    return result


def reset_admin(
    session: Session,
    phone: str,
    password: str,
    *,
    account_id: int | None = None,
    free_parent_phone: bool = False,
) -> User:
    """Gives the admin account `account_id` (or the one that already has the phone, or a new one) the phone and the
    password. Raises ResetError when a decision is needed (a parent owns the phone, or which account to use)."""
    phone = normalize_phone(phone)
    password = TypeAdapter(Password).validate_python(password)
    users = UserRepository(session)

    owner = users.get_by_phone(phone)
    if owner is not None and owner.role != Role.COACH:
        if not free_parent_phone:
            guardian = session.scalar(select(Guardian).where(Guardian.user_id == owner.id))
            name = guardian.full_name if guardian else "sin nombre"
            raise ResetError(f"El celular ya es de una cuenta de PADRE (usuario {owner.id}, acudiente: {name}).")
        owner.phone = None  # that parent account keeps its data but can not log in until it gets another phone
        session.flush()
        owner = None

    if owner is not None:
        target = owner
    elif account_id is not None:
        target = session.get(User, account_id)
        if target is None or target.role != Role.COACH:
            raise ResetError(f"El usuario {account_id} no es una cuenta de profesor/administrador.")
    else:
        target = User(phone=phone, password_hash="", role=Role.COACH)
        session.add(target)
        session.flush()

    target.phone = phone
    target.password_hash = hash_password(password)
    target.is_admin = True
    target.is_active = True
    target.must_change_password = False
    target.password_changed_at = datetime.now(timezone.utc)
    if session.scalar(select(Coach).where(Coach.user_id == target.id)) is None:
        session.add(Coach(user_id=target.id, full_name="Administrador", role_title="Administrador", is_public=False))
    session.commit()
    return target


def _database_label() -> str:
    url = urlsplit(config.DATABASE_URL.replace("+psycopg", ""))
    if url.scheme.startswith("sqlite"):
        return f"SQLite local ({url.path})"
    return f"PostgreSQL en {url.hostname}"


PLACEHOLDERS = ("TU_REF", "TU_CLAVE", "TU_REGION")


def _can_connect() -> bool:
    """Checks the connection with a 15 s limit instead of waiting forever, and catches the example URL."""
    from sqlalchemy import create_engine, text

    if any(mark in config.DATABASE_URL.upper() for mark in PLACEHOLDERS):
        print()
        print("La DATABASE_URL todavía tiene las marcas del ejemplo (TU_REF, TU_CLAVE, TU_REGION).")
        print("Copia la URL real en Supabase → Connect → Session pooler y vuelve a hacer el set.")
        return False
    if config.DATABASE_URL.startswith("sqlite"):
        return True
    print("Conectando (máximo 15 s)…")
    try:
        probe = create_engine(config.DATABASE_URL, connect_args={"connect_timeout": 15}, pool_pre_ping=False)
        with probe.connect() as conn:
            conn.execute(text("SELECT 1"))
        probe.dispose()
        return True
    except Exception as error:  # noqa: BLE001 - explain any connection problem in Spanish
        message = str(error).splitlines()[0][:200]
        print()
        print(f"No se pudo conectar a la base de datos: {message}")
        print("Revisa la URL (Session pooler, puerto 5432) y la contraseña de la base en Supabase.")
        return False


def _ask(prompt: str) -> str:
    try:
        return input(prompt).strip()
    except EOFError:
        sys.exit(1)


def main() -> None:
    from database import SessionLocal, engine
    from migrations import apply_migrations

    print("\n=== Recuperar el acceso de un administrador ===")
    print(f"Base de datos: {_database_label()}")
    if _ask("¿Es la base correcta? Escribe SI para continuar: ").upper() != "SI":
        print("Cancelado.")
        return
    if not _can_connect():
        return
    apply_migrations(engine)  # adds the new columns if Render has not started the new version yet

    with SessionLocal() as session:
        raw_phone = _ask("Celular del administrador (ej. 3005551234): ")
        try:
            phone = normalize_phone(raw_phone)
        except ValueError as error:
            print(error)
            return

        free_parent = False
        owner = UserRepository(session).get_by_phone(phone)
        if owner is not None and owner.role != Role.COACH:
            guardian = session.scalar(select(Guardian).where(Guardian.user_id == owner.id))
            print(f"\nEse celular está en una cuenta de PADRE (usuario {owner.id}, acudiente: "
                  f"{guardian.full_name if guardian else 'sin nombre'}). Suele ser un registro de prueba hecho con tu número.")
            print("Para usarlo en el admin se le quita a esa cuenta (sus datos quedan; para que entre otra vez hay que "
                  "darle otro celular).")
            if _ask("Escribe LIBERAR para continuar: ").upper() != "LIBERAR":
                print("Cancelado.")
                return
            free_parent = True
            owner = None

        account_id = None
        if owner is None:
            candidates = admin_candidates(session)
            if candidates:
                print("\nCuentas de administrador encontradas:")
                for number, candidate in enumerate(candidates, start=1):
                    print(f"  {number}. {candidate.label}")
                print("  N. Crear una cuenta de administrador nueva")
                choice = _ask("¿A cuál le pongo este celular? (número o N): ").upper()
                if choice != "N":
                    try:
                        account_id = candidates[int(choice) - 1].user.id
                    except (ValueError, IndexError):
                        print("Opción no válida. Cancelado.")
                        return
        else:
            print(f"\nEl celular ya es de la cuenta de profesor/admin usuario {owner.id}: se le cambia la contraseña.")

        while True:
            password = getpass.getpass("Nueva contraseña (no se ve al escribir): ")
            if password != getpass.getpass("Repítela: "):
                print("No coinciden. Intenta de nuevo.")
                continue
            try:
                TypeAdapter(Password).validate_python(password)
                break
            except ValidationError:
                print("Debe tener al menos 8 caracteres, con letras y números.")

        try:
            user = reset_admin(session, phone, password, account_id=account_id, free_parent_phone=free_parent)
        except ResetError as error:
            print(f"No se hizo ningún cambio: {error}")
            return

    print(f"\nListo: el usuario {user.id} es administrador y entra con el celular {phone}.")
    print("El bloqueo por intentos fallidos se levanta solo en el próximo ingreso.")
    print(f"IMPORTANTE: en Render, ADMIN_PHONES debe incluir {phone}; si no, el próximo arranque le quita el permiso.")


if __name__ == "__main__":
    main()

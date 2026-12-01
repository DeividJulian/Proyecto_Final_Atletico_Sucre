"""Production safety: no test accounts, no test password for admins, clear failure when misconfigured."""
import pytest
from sqlalchemy import func, select

import config
import seed
from database import SessionLocal
from models import Category, Guardian, User
from repositories import UserRepository
from services.admins import ensure_admins


@pytest.fixture
def production(monkeypatch):
    monkeypatch.setattr(config, "ENVIRONMENT", "production")
    monkeypatch.setattr(config, "IS_DEVELOPMENT", False)


def test_production_requires_admin_initial_password(production, monkeypatch):
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "")
    monkeypatch.setattr(config, "ADMIN_PHONES", ["+573009998877"])
    with SessionLocal() as session, pytest.raises(config.ConfigError, match="ADMIN_PASSWORD_INICIAL"):
        ensure_admins(session)
    with SessionLocal() as session:
        assert UserRepository(session).get_by_phone("+573009998877") is None


def test_production_never_uses_seed_password_for_admins(production, monkeypatch):
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "")
    assert config.admin_initial_password() == ""
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "ClaveAdminSegura2026")
    assert config.admin_initial_password() == "ClaveAdminSegura2026"


def test_production_rejects_short_admin_password(production, monkeypatch):
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "corta1")
    with pytest.raises(config.ConfigError, match="10 caracteres"):
        config.check_production_settings()


def test_development_falls_back_to_seed_password(monkeypatch):
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "")
    assert config.IS_DEVELOPMENT is True
    assert config.admin_initial_password() == config.SEED_PASSWORD


def test_seed_in_production_creates_no_test_accounts(production, monkeypatch):
    monkeypatch.setattr(config, "ADMIN_INITIAL_PASSWORD", "ClaveAdminSegura2026")
    seed.run()
    with SessionLocal() as session:
        for phone in (seed.COACH_TEST_PHONE, seed.PARENT_TEST_PHONE, seed.PARENT2_TEST_PHONE):
            assert UserRepository(session).get_by_phone(phone) is None
        assert session.scalar(select(func.count()).select_from(Guardian)) == 0
        # The club data is loaded
        assert session.scalar(select(Category).where(Category.name == "Categoría 2018-2020")) is not None


def test_seed_in_development_creates_test_accounts():
    seed.run()
    with SessionLocal() as session:
        coach = UserRepository(session).get_by_phone(seed.COACH_TEST_PHONE)
        assert coach is not None and coach.is_admin is False
        assert UserRepository(session).get_by_phone(seed.PARENT_TEST_PHONE) is not None
        assert session.scalar(select(func.count()).select_from(User).where(User.is_admin.is_(True))) == 2


def test_supabase_url_is_normalized():
    assert config._normalize_database_url("postgresql://u:p@host:5432/postgres") == "postgresql+psycopg://u:p@host:5432/postgres"
    assert config._normalize_database_url("postgres://u:p@host/db") == "postgresql+psycopg://u:p@host/db"
    assert config._normalize_database_url("sqlite:///x.db") == "sqlite:///x.db"


def test_postgres_engine_options_for_supabase_pooler():
    from database import _engine_options

    options = _engine_options("postgresql+psycopg://u:p@aws-0-us-east-1.pooler.supabase.com:5432/postgres")
    assert options["pool_pre_ping"] is True
    assert options["connect_args"] == {"prepare_threshold": None}
    assert "prepare_threshold" not in _engine_options("sqlite:///x.db").get("connect_args", {})


def test_supabase_url_keeps_only_the_origin():
    assert config._origin("https://abc.supabase.co/rest/v1/") == "https://abc.supabase.co"
    assert config._origin("https://abc.supabase.co") == "https://abc.supabase.co"
    assert config._origin("") == ""


def test_admin_phones_are_normalized_and_capped():
    assert config._phones("300 111 0001, +57 300-111-0002, 3001110001, abc") == ["+573001110001", "+573001110002"]


def test_empty_admin_phones_keeps_current_admins(monkeypatch):
    monkeypatch.setattr(config, "ADMIN_PHONES", [])
    with SessionLocal() as session:
        before = [a.id for a in UserRepository(session).admins()]
        assert before and [a.id for a in ensure_admins(session)] == before


def test_old_email_admin_is_linked_to_its_phone_and_keeps_password(monkeypatch):
    """Migration: ADMIN_EMAILS[i] (old admin without phone) receives ADMIN_PHONES[i]."""
    from security import hash_password, verify_password

    with SessionLocal() as session:
        old = User(email="viejo.admin@club.co", password_hash=hash_password("ClaveVieja2026"), role="coach", is_admin=True)
        session.add(old)
        session.commit()
        old_id = old.id
    monkeypatch.setattr(config, "LEGACY_ADMIN_EMAILS", ["viejo.admin@club.co"])
    monkeypatch.setattr(config, "ADMIN_PHONES", ["+573005550000", "+573001110002"])
    with SessionLocal() as session:
        ensure_admins(session)
        user = UserRepository(session).get_by_phone("+573005550000")
        assert user.id == old_id and user.is_admin
        assert verify_password("ClaveVieja2026", user.password_hash)
        # The admin no longer listed loses the flag
        assert UserRepository(session).get_by_phone("+573001110001").is_admin is False


def test_parent_phones_are_backfilled_by_the_migration(client, family_a):
    """Production rows created before the change: users.phone empty → guardian's phone."""
    from database import engine
    from migrations import migrate_login_to_phone

    with SessionLocal() as session:
        user = UserRepository(session).get_by_phone("+573101000001")
        user.phone = None
        session.commit()
    migrate_login_to_phone(engine)
    with SessionLocal() as session:
        assert UserRepository(session).get_by_phone("+573101000001") is not None

"""Production incident: the admin could not log in with the phone after the email → phone change.

Case 1: ADMIN_EMAILS was no longer in Render → the old admin must still be linked (and keep its password).
Case 2: the admin's phone was already used by a parent (test registration) → nobody may lose the admin flag.
Plus the emergency script (scripts/reset_admin.py) and the lock-out lifted by a password change.
"""
import pytest

import config
from conftest import PARENT_PASSWORD, auth, login, player_payload, register_parent
from database import SessionLocal
from models import User
from repositories import UserRepository
from scripts.reset_admin import ResetError, admin_candidates, reset_admin
from security import hash_password, verify_password
from services.admins import ensure_admins

OLD_PASSWORD = "MiClaveDeSiempre2026"


def _old_admin(email: str = "admin.viejo@club.co") -> int:
    """An admin account from before the change: email, no phone."""
    with SessionLocal() as session:
        user = User(email=email, password_hash=hash_password(OLD_PASSWORD), role="coach", is_admin=True)
        session.add(user)
        session.commit()
        return user.id


def test_case_1_old_admin_is_linked_even_without_admin_emails(client, monkeypatch):
    with SessionLocal() as session:  # the admins of the test setup already have phones: drop their flag
        for admin in UserRepository(session).admins():
            admin.is_admin = False
        session.commit()
    old_id = _old_admin()
    monkeypatch.setattr(config, "LEGACY_ADMIN_EMAILS", [])  # ADMIN_EMAILS deleted from Render
    monkeypatch.setattr(config, "ADMIN_PHONES", ["+573005551234"])
    with SessionLocal() as session:
        ensure_admins(session)
        user = UserRepository(session).get_by_phone("+573005551234")
        assert user.id == old_id and user.is_admin and verify_password(OLD_PASSWORD, user.password_hash)
    me = client.get("/auth/me", headers=auth(login(client, "300 555 1234", OLD_PASSWORD))).json()
    assert me["is_admin"] is True


def test_case_2_phone_of_a_parent_never_removes_the_admin(client, monkeypatch):
    old_id = _old_admin()
    # A test parent registered in production with the admin's own phone
    register_parent(client, "3005551234", "1085000077", [player_payload("1000000077")])
    monkeypatch.setattr(config, "LEGACY_ADMIN_EMAILS", [])
    monkeypatch.setattr(config, "ADMIN_PHONES", ["+573005551234"])
    with SessionLocal() as session:
        ensure_admins(session)
        assert session.get(User, old_id).is_admin is True  # still admin: the script can fix it
        assert UserRepository(session).get_by_phone("+573005551234").role == "parent"


def test_reset_admin_frees_the_phone_from_the_parent_and_links_the_admin(client):
    old_id = _old_admin()
    register_parent(client, "3005551234", "1085000077", [player_payload("1000000077")])
    with SessionLocal() as session:
        with pytest.raises(ResetError, match="PADRE"):
            reset_admin(session, "3005551234", "NuevaClave2027", account_id=old_id)
        session.rollback()
        assert any(c.user.id == old_id for c in admin_candidates(session))
        user = reset_admin(session, "+57 300 555 1234", "NuevaClave2027", account_id=old_id, free_parent_phone=True)
        assert user.id == old_id and user.is_admin and user.must_change_password is False
    me = client.get("/auth/me", headers=auth(login(client, "3005551234", "NuevaClave2027"))).json()
    assert me["is_admin"] is True and me["id"] == old_id


def test_reset_admin_creates_an_admin_when_there_is_none(client):
    with SessionLocal() as session:
        user = reset_admin(session, "3009990000", "NuevaClave2027")
        assert user.is_admin and user.role == "coach"
    assert login(client, "3009990000", "NuevaClave2027")


def test_reset_admin_rejects_a_weak_password(client):
    from pydantic import ValidationError

    with SessionLocal() as session, pytest.raises(ValidationError):
        reset_admin(session, "3009990000", "corta")


def test_password_change_lifts_the_login_lockout(client, family_a, admin_token):
    for _ in range(5):
        client.post("/auth/login", json={"phone": "3101000001", "password": "Equivocada1"})
    assert client.post("/auth/login", json={"phone": "3101000001", "password": PARENT_PASSWORD}).status_code == 429

    # The admin (or the emergency script) sets a new password → the old failures no longer block that phone
    temporary = client.post(f"/admin/users/{family_a['user']['id']}/temporary-password", headers=auth(admin_token)).json()
    assert login(client, "3101000001", temporary["password"])

from conftest import COACH_PHONE, PARENT_PASSWORD, auth, login
from database import SessionLocal
from repositories import UserRepository


def test_only_two_admins_from_admin_phones(client):
    with SessionLocal() as session:
        admins = UserRepository(session).admins()
        assert [a.phone for a in admins] == ["+573001110001", "+573001110002"]
        assert all(a.role == "coach" for a in admins)
        assert all(a.must_change_password for a in admins)


def test_restart_does_not_reset_admin_password(client, admin_token):
    """After the admin changes the password, a restart (ensure_admins again) must keep the new one."""
    from main import init_database

    changed = client.post(
        "/auth/password/change",
        headers=auth(admin_token),
        json={"current_password": "AdminPass123", "new_password": "MiNuevaClave2026"},
    )
    assert changed.status_code == 200

    init_database()  # what Render does on every start
    init_database()

    assert client.post("/auth/login", json={"phone": "3001110001", "password": "AdminPass123"}).status_code == 401
    me = client.get("/auth/me", headers=auth(login(client, "3001110001", "MiNuevaClave2026"))).json()
    assert me["is_admin"] is True
    assert me["must_change_password"] is False  # not raised again by the restart


def test_admin_is_coach_check_constraint(client):
    import pytest
    from sqlalchemy.exc import IntegrityError

    from models import User

    with SessionLocal() as session:
        session.add(User(phone="+573209999999", password_hash="x", role="parent", is_admin=True))
        with pytest.raises(IntegrityError):
            session.commit()


def test_parent_can_not_use_coach_or_admin_routes(client, family_a):
    token = login(client, "3101000001", PARENT_PASSWORD)
    assert client.get("/coach/categories", headers=auth(token)).status_code == 403
    assert client.get("/admin/stats", headers=auth(token)).status_code == 403
    assert client.get("/admin/venues", headers=auth(token)).status_code == 403


def test_coach_can_not_use_admin_or_parent_routes(client, coach_token):
    assert client.get("/admin/stats", headers=auth(coach_token)).status_code == 403
    assert client.post("/admin/categories", headers=auth(coach_token), json={}).status_code == 403
    assert client.get("/me/players", headers=auth(coach_token)).status_code == 403


def test_admin_reaches_admin_and_coach_routes(client, admin_token):
    assert client.get("/admin/stats", headers=auth(admin_token)).status_code == 200
    # An admin works with every category
    assert len(client.get("/coach/categories", headers=auth(admin_token)).json()) == 3


def test_coach_only_sees_own_categories(client, coach_token):
    names = [c["name"] for c in client.get("/coach/categories", headers=auth(coach_token)).json()]
    assert names == ["Categoría 2014-2015"]


def test_admin_cannot_be_created_through_coach_accounts(client, admin_token):
    coach = client.post("/admin/coaches", headers=auth(admin_token), json={"full_name": "Nuevo Profesor"}).json()
    account = client.post(
        f"/admin/coaches/{coach['id']}/account", headers=auth(admin_token),
        json={"phone": "3201000001", "password": "Profesor123"},
    )
    assert account.status_code == 201
    me = client.get("/auth/me", headers=auth(login(client, "3201000001", "Profesor123"))).json()
    assert me["role"] == "coach" and me["is_admin"] is False


def test_public_endpoints_need_no_session(client):
    assert client.get("/health").json() == {"status": "ok"}
    club = client.get("/public/club").json()
    assert club["monthly_fee"] == 65000 and club["enrollment_fee"] == 20000 and club["due_day"] == 5
    assert club["nequi_number"] is None
    assert club["payment_contact_message"] == "Consulta los datos de pago por WhatsApp"
    assert len(client.get("/public/categories").json()) == 3
    coaches = client.get("/public/coaches").json()
    assert all(c["phone"] is None and c["user_id"] is None for c in coaches)
    assert COACH_PHONE not in str(coaches)


def test_cors_only_allows_known_origins(client):
    def preflight(origin):
        return client.options("/health", headers={"Origin": origin, "Access-Control-Request-Method": "GET"})

    assert preflight("http://localhost:4200").headers.get("access-control-allow-origin") == "http://localhost:4200"
    assert preflight("https://atletico-sucre.vercel.app").headers.get("access-control-allow-origin")
    assert "access-control-allow-origin" not in preflight("https://otro-sitio.com").headers


def test_admin_deactivates_and_reactivates_a_coach_account(client, admin_token):
    coach = client.post("/admin/coaches", headers=auth(admin_token), json={"full_name": "Profesor Temporal"}).json()
    created = client.post(f"/admin/coaches/{coach['id']}/account", headers=auth(admin_token),
                          json={"phone": "3201000002", "password": "Temporal123"}).json()
    assert created["account_active"] is True

    off = client.post(f"/admin/coaches/{coach['id']}/account/active", headers=auth(admin_token), params={"active": False})
    assert off.json()["account_active"] is False
    response = client.post("/auth/login", json={"phone": "3201000002", "password": "Temporal123"})
    assert response.status_code == 401

    on = client.post(f"/admin/coaches/{coach['id']}/account/active", headers=auth(admin_token), params={"active": True})
    assert on.json()["account_active"] is True
    assert login(client, "3201000002", "Temporal123")
    # The public site never exposes account data
    assert all(c["account_active"] is None for c in client.get("/public/coaches").json())


def test_admin_changes_a_coach_login_phone(client, admin_token):
    coach = client.post("/admin/coaches", headers=auth(admin_token), json={"full_name": "Profe Celular"}).json()
    client.post(f"/admin/coaches/{coach['id']}/account", headers=auth(admin_token),
                json={"phone": "3201000003", "password": "Profesor123"})
    taken = client.put(f"/admin/coaches/{coach['id']}/account/phone", headers=auth(admin_token), json={"phone": COACH_PHONE})
    assert taken.status_code == 409
    changed = client.put(f"/admin/coaches/{coach['id']}/account/phone", headers=auth(admin_token), json={"phone": "320 100 0004"})
    assert changed.json()["phone"] == "+573201000004"
    assert login(client, "3201000004", "Profesor123")


def test_admin_generates_a_temporary_password(client, family_a, admin_token):
    from urllib.parse import unquote

    user_id = family_a["user"]["id"]
    result = client.post(f"/admin/users/{user_id}/temporary-password", headers=auth(admin_token))
    assert result.status_code == 200
    body = result.json()
    assert len(body["password"]) == 10 and body["phone"] == "+573101000001"
    assert body["whatsapp_url"].startswith("https://wa.me/573101000001?text=")
    assert body["password"] in unquote(body["whatsapp_url"])

    # The old password stops working and the new one forces a change
    assert client.post("/auth/login", json={"phone": "3101000001", "password": PARENT_PASSWORD}).status_code == 401
    me = client.get("/auth/me", headers=auth(login(client, "3101000001", body["password"]))).json()
    assert me["must_change_password"] is True


def test_temporary_password_rules(client, family_a, admin_token, coach_token):
    me = client.get("/auth/me", headers=auth(admin_token)).json()
    assert client.post(f"/admin/users/{me['id']}/temporary-password", headers=auth(admin_token)).status_code == 400
    assert client.post("/admin/users/9999/temporary-password", headers=auth(admin_token)).status_code == 404
    parent = family_a["user"]["id"]
    assert client.post(f"/admin/users/{parent}/temporary-password", headers=auth(coach_token)).status_code == 403

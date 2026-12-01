from conftest import PARENT_PASSWORD, auth, login, player_payload, register_payload


def test_register_parent_with_two_children(client, family_a):
    assert family_a["access_token"]
    assert family_a["user"]["role"] == "parent"
    assert family_a["user"]["is_admin"] is False
    assert family_a["guardian"]["phone"] == "3101000001"
    assert family_a["user"]["phone"] == "+573101000001"  # login = guardian's WhatsApp, normalized
    players = family_a["players"]
    assert len(players) == 2
    assert {p["enrollment_status"] for p in players} == {"pending"}
    assert [p["category"]["name"] for p in players] == ["Categoría 2014-2015", "Categoría 2016-2017"]
    assert players[0]["monthly_fee"] == 65000
    # Studies in the morning → trains in the afternoon
    assert players[0]["training_shift"] == "afternoon"


def test_girl_goes_to_female_category(client):
    data = client.post(
        "/auth/register",
        json=register_payload("3101000009", "1085000009", [player_payload("1000000009", sex="F")]),
    ).json()
    assert data["players"][0]["category"]["name"] == "Femenino"


def test_register_requires_data_policy(client):
    payload = register_payload("3101000003", "1085000003", [player_payload("1000000004")], accept_data_policy=False)
    response = client.post("/auth/register", json=payload)
    assert response.status_code == 422
    assert "política de tratamiento de datos" in response.json()["detail"]


def test_register_rejects_duplicate_phone_and_documents(client, family_a):
    # Same number written another way is still the same account
    same_phone = register_payload("+57 310 100 0001", "1085000004", [player_payload("1000000005")])
    response = client.post("/auth/register", json=same_phone)
    assert response.status_code == 409 and "celular" in response.json()["detail"]

    same_child = register_payload("3101000005", "1085000005", [player_payload("1000000001")])
    response = client.post("/auth/register", json=same_child)
    assert response.status_code == 409
    assert "1000000001" in response.json()["detail"]


def test_register_rejects_birth_year_without_category(client):
    payload = register_payload("3101000006", "1085000006", [player_payload("1000000006", birth="2012-01-01")])
    response = client.post("/auth/register", json=payload)
    assert response.status_code == 400
    assert "2012" in response.json()["detail"]
    # Nothing half-saved: the phone is still free
    payload["players"] = [player_payload("1000000006")]
    assert client.post("/auth/register", json=payload).status_code == 201


def test_validation_messages_are_in_spanish(client):
    payload = register_payload("3101000007", "1085000007", [player_payload("1000000007", emergency_contact_phone="12")])
    payload["password"] = "corta"
    response = client.post("/auth/register", json=payload)
    assert response.status_code == 422
    detail = response.json()["detail"]
    assert "8 caracteres" in detail
    assert "celular colombiano" in detail


def test_login_and_me(client, family_a):
    token = login(client, "3101000001", PARENT_PASSWORD)
    me = client.get("/auth/me", headers=auth(token)).json()
    assert me["phone"] == "+573101000001" and "email" not in me
    assert me["display_name"] == "Andrés Castro"


def test_login_wrong_password(client, family_a):
    response = client.post("/auth/login", json={"phone": "3101000001", "password": "Incorrecta1"})
    assert response.status_code == 401
    assert response.json() == {"detail": "Celular o contraseña incorrectos."}


def test_login_accepts_any_phone_format(client, family_a):
    for written in ("3101000001", "310 100 0001", "+57 310-100-0001", "573101000001"):
        assert login(client, written, PARENT_PASSWORD)
    bad = client.post("/auth/login", json={"phone": "12345", "password": PARENT_PASSWORD})
    assert bad.status_code == 422 and "celular colombiano" in bad.json()["detail"]


def test_password_is_stored_hashed(client, family_a):
    from database import SessionLocal
    from repositories import UserRepository

    with SessionLocal() as session:
        user = UserRepository(session).get_by_phone("+573101000001")
        assert user.password_hash != PARENT_PASSWORD
        assert user.password_hash.startswith("$2")


def test_password_recovery_by_email_no_longer_exists(client):
    assert client.post("/auth/password/forgot", json={"phone": "3101000001"}).status_code == 404
    assert client.post("/auth/password/reset", json={"phone": "3101000001"}).status_code == 404


def test_parent_changing_phone_changes_the_login(client, family_a, family_b):
    token = login(client, "3101000001", PARENT_PASSWORD)
    taken = client.put("/me/guardian", headers=auth(token), json={"phone": "3101000002"})
    assert taken.status_code == 409
    assert client.put("/me/guardian", headers=auth(token), json={"phone": "315 000 1111"}).status_code == 200
    assert login(client, "3150001111", PARENT_PASSWORD)
    assert client.post("/auth/login", json={"phone": "3101000001", "password": PARENT_PASSWORD}).status_code == 401


def test_no_token_and_bad_token(client):
    assert client.get("/auth/me").status_code == 401
    response = client.get("/auth/me", headers=auth("token-falso"))
    assert response.status_code == 401
    assert "sesión" in response.json()["detail"]

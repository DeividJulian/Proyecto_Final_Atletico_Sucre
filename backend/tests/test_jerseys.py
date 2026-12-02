"""Jersey numbers chosen when enrolling: 1-100, unique per category among pending/approved players."""
from conftest import auth, player_payload, register_payload

from services.jerseys import JERSEY_TAKEN, JerseyService

BOY_2015 = {"birth": "2015-04-10", "sex": "M"}  # Categoría 2014-2015
BOY_2016 = {"birth": "2016-09-01", "sex": "M"}  # Categoría 2016-2017


def _available(client, **params):
    response = client.get("/public/jersey-numbers", params=params)
    assert response.status_code == 200, response.text
    return response.json()


def _register(client, phone, guardian_doc, players):
    return client.post("/auth/register", json=register_payload(phone, guardian_doc, players))


def test_available_numbers_by_birth_date_and_sex(client):
    data = _available(client, birth_date="2015-04-10", sex="M")
    assert data["category_name"] == "Categoría 2014-2015"
    assert data["available"] == list(range(1, 101))
    girl = _available(client, birth_date="2015-04-10", sex="F")
    assert girl["category_name"] == "Femenino"
    none = _available(client, birth_date="2005-01-01", sex="M")
    assert none == {"category_id": None, "category_name": None, "available": []}
    assert client.get("/public/jersey-numbers").status_code == 400


def test_taken_number_is_not_offered_and_is_rejected(client):
    first = _register(client, "3101000011", "1085000011", [player_payload("1000000011", jersey_number=10, **BOY_2015)])
    assert first.status_code == 201
    category_id = first.json()["players"][0]["category"]["id"]
    assert 10 not in _available(client, category_id=category_id)["available"]

    second = _register(client, "3101000012", "1085000012", [player_payload("1000000012", jersey_number=10, **BOY_2015)])
    assert second.status_code == 409 and "no está disponible" in second.json()["detail"]
    # Same number in another category is fine
    other = _register(client, "3101000013", "1085000013", [player_payload("1000000013", jersey_number=10, **BOY_2016)])
    assert other.status_code == 201


def test_race_between_two_registrations_gives_409(client, monkeypatch):
    """Both families saw number 7 free; the database index stops the second one."""
    assert _register(client, "3101000021", "1085000021",
                     [player_payload("1000000021", jersey_number=7, **BOY_2015)]).status_code == 201
    monkeypatch.setattr(JerseyService, "ensure_free", lambda *args, **kwargs: None)  # the check already "passed"
    late = _register(client, "3101000022", "1085000022", [player_payload("1000000022", jersey_number=7, **BOY_2015)])
    assert late.status_code == 409
    assert late.json()["detail"] == JERSEY_TAKEN
    # Nothing half-saved: the account of the second family does not exist
    retry = _register(client, "3101000022", "1085000022", [player_payload("1000000022", jersey_number=8, **BOY_2015)])
    assert retry.status_code == 201


def test_rejection_frees_the_number(client, admin_token):
    created = _register(client, "3101000031", "1085000031", [player_payload("1000000031", jersey_number=5, **BOY_2015)])
    player = created.json()["players"][0]
    client.post(f"/admin/enrollments/{player['id']}/reject", headers=auth(admin_token), json={"reason": "Prueba de rechazo"})
    assert 5 in _available(client, category_id=player["category"]["id"])["available"]
    again = _register(client, "3101000032", "1085000032", [player_payload("1000000032", jersey_number=5, **BOY_2015)])
    assert again.status_code == 201


def test_siblings_in_the_same_form(client):
    same = _register(client, "3101000041", "1085000041", [
        player_payload("1000000041", jersey_number=9, first_names="Juan", **BOY_2015),
        player_payload("1000000042", jersey_number=9, first_names="Pedro", birth="2014-02-02", sex="M"),
    ])
    assert same.status_code == 409 and "no pueden tener el mismo número" in same.json()["detail"]
    different_category = _register(client, "3101000041", "1085000041", [
        player_payload("1000000041", jersey_number=9, first_names="Juan", **BOY_2015),
        player_payload("1000000042", jersey_number=9, first_names="Pedro", **BOY_2016),
    ])
    assert different_category.status_code == 201


def test_admin_category_change_asks_for_another_number(client, admin_token):
    a = _register(client, "3101000051", "1085000051", [player_payload("1000000051", jersey_number=11, **BOY_2016)])
    b = _register(client, "3101000052", "1085000052", [player_payload("1000000052", jersey_number=11, **BOY_2015)])
    moving = b.json()["players"][0]
    target = a.json()["players"][0]["category"]["id"]
    blocked = client.put(f"/admin/players/{moving['id']}", headers=auth(admin_token), json={"category_id": target})
    assert blocked.status_code == 409 and "11" in blocked.json()["detail"]
    ok = client.put(f"/admin/players/{moving['id']}", headers=auth(admin_token),
                    json={"category_id": target, "jersey_number": 100})
    assert ok.status_code == 200 and ok.json()["jersey_number"] == 100


def test_coach_changes_number_with_the_same_rule(client, admin_token, coach_token):
    first = _register(client, "3101000061", "1085000061", [player_payload("1000000061", jersey_number=3, **BOY_2015)])
    second = _register(client, "3101000062", "1085000062", [player_payload("1000000062", jersey_number=4, **BOY_2015)])
    for created in (first, second):
        client.post(f"/admin/enrollments/{created.json()['players'][0]['id']}/approve", headers=auth(admin_token))
    target = second.json()["players"][0]["id"]
    taken = client.put(f"/coach/players/{target}/sports", headers=auth(coach_token), json={"jersey_number": 3})
    assert taken.status_code == 409
    free = client.put(f"/coach/players/{target}/sports", headers=auth(coach_token), json={"jersey_number": 33})
    assert free.status_code == 200 and free.json()["jersey_number"] == 33


def test_range_is_1_to_100(client):
    ok = _register(client, "3101000071", "1085000071", [player_payload("1000000071", jersey_number=100, **BOY_2015)])
    assert ok.status_code == 201
    for bad in (0, 101):
        response = _register(client, "3101000072", "1085000072", [player_payload("1000000072", jersey_number=bad, **BOY_2015)])
        assert response.status_code == 422 and "número de camiseta" in response.json()["detail"]


def test_available_numbers_endpoint_is_rate_limited(client):
    for _ in range(120):
        client.get("/public/jersey-numbers", params={"birth_date": "2015-04-10", "sex": "M"})
    assert client.get("/public/jersey-numbers", params={"birth_date": "2015-04-10", "sex": "M"}).status_code == 429

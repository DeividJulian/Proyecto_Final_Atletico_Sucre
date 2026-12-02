"""Fase 9: attempt limits, session/role checks on every private route and upload validation."""
import io
import re

import pytest

import config
from conftest import COACH_PHONE, COACH_PASSWORD, PARENT_PASSWORD, auth, login
from main import app
from services.rate_limit import LOGIN_BY_PHONE, RateLimiter, client_ip

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
PRIVATE_PREFIXES = ("/me", "/coach", "/admin")


# ---------- attempt limits

def test_login_is_blocked_after_five_failures_with_spanish_message(client, family_a):
    for _ in range(5):
        response = client.post("/auth/login", json={"phone": "3101000001", "password": "Equivocada1"})
        assert response.status_code == 401
    blocked = client.post("/auth/login", json={"phone": "3101000001", "password": PARENT_PASSWORD})
    assert blocked.status_code == 429
    assert "Demasiados intentos" in blocked.json()["detail"] and "minutos" in blocked.json()["detail"]
    assert int(blocked.headers["Retry-After"]) > 0
    # Another account from the same IP still works (the IP limit is higher)
    assert client.post("/auth/login", json={"phone": COACH_PHONE, "password": COACH_PASSWORD}).status_code == 200


def test_successful_login_clears_the_phone_counter(client, family_a):
    for _ in range(4):
        client.post("/auth/login", json={"phone": "3101000001", "password": "Equivocada1"})
    login(client, "3101000001", PARENT_PASSWORD)
    for _ in range(4):
        assert client.post("/auth/login", json={"phone": "3101000001", "password": "Equivocada1"}).status_code == 401


def test_login_is_limited_by_ip_across_phones(client):
    for index in range(20):
        client.post("/auth/login", json={"phone": f"31099{index:05d}", "password": "Equivocada1"})
    response = client.post("/auth/login", json={"phone": "3101000005", "password": "Equivocada1"})
    assert response.status_code == 429


def test_phone_limit_counts_every_way_of_writing_the_number(client, family_a):
    for written in ("3101000001", "310 100 0001", "+57 3101000001", "573101000001", "310-100-0001"):
        client.post("/auth/login", json={"phone": written, "password": "Equivocada1"})
    assert client.post("/auth/login", json={"phone": "3101000001", "password": PARENT_PASSWORD}).status_code == 429


def test_limiter_window_expires():
    now = [0.0]
    limiter = RateLimiter(clock=lambda: now[0])
    for _ in range(LOGIN_BY_PHONE.limit):
        limiter.hit(LOGIN_BY_PHONE, "+573000000000")
    assert limiter.retry_after(LOGIN_BY_PHONE, "+573000000000") > 0
    now[0] += LOGIN_BY_PHONE.window_seconds + 1
    assert limiter.retry_after(LOGIN_BY_PHONE, "+573000000000") == 0


def test_client_ip_uses_the_proxy_headers():
    class FakeRequest:
        def __init__(self, headers):
            self.headers, self.client = headers, None

    assert client_ip(FakeRequest({"cf-connecting-ip": "1.1.1.1", "x-forwarded-for": "9.9.9.9"})) == "1.1.1.1"
    assert client_ip(FakeRequest({"x-forwarded-for": "2.2.2.2, 10.0.0.1"})) == "2.2.2.2"
    assert client_ip(FakeRequest({})) == "unknown"


# ---------- every private route checks the session and the role

def _private_routes():
    """Every documented route under /me, /coach and /admin (taken from the OpenAPI schema)."""
    for path, operations in app.openapi()["paths"].items():
        if path.startswith(PRIVATE_PREFIXES):
            for method in operations:
                yield method.upper(), re.sub(r"\{[^}]+\}", "1", path)


def test_there_are_private_routes_to_check():
    assert len(list(_private_routes())) > 50


@pytest.mark.parametrize("method,path", list(_private_routes()))
def test_every_private_route_requires_a_session(client, method, path):
    assert client.request(method, path).status_code == 401


def test_every_admin_route_rejects_parent_and_coach(client, family_a, coach_token):
    parent = login(client, "3101000001", PARENT_PASSWORD)
    for method, path in _private_routes():
        if path.startswith("/admin"):
            assert client.request(method, path, headers=auth(parent)).status_code == 403, path
            assert client.request(method, path, headers=auth(coach_token)).status_code == 403, path


def test_every_parent_route_rejects_staff(client, coach_token, admin_token):
    for method, path in _private_routes():
        if path.startswith("/me"):
            assert client.request(method, path, headers=auth(coach_token)).status_code == 403, path
            assert client.request(method, path, headers=auth(admin_token)).status_code == 403, path


def test_every_coach_route_rejects_parents(client, family_a):
    parent = login(client, "3101000001", PARENT_PASSWORD)
    for method, path in _private_routes():
        if path.startswith("/coach"):
            assert client.request(method, path, headers=auth(parent)).status_code == 403, path


def test_coach_can_not_touch_players_or_sessions_of_other_categories(client, family_a, admin_token, coach_token):
    other = family_a["players"][1]  # Categoría 2016-2017, without this coach
    client.post(f"/admin/enrollments/{other['id']}/approve", headers=auth(admin_token))
    headers = auth(coach_token)
    assert client.get(f"/coach/players/{other['id']}/payments", headers=headers).status_code == 404
    assert client.get(f"/coach/players/{other['id']}/notes", headers=headers).status_code == 404
    assert client.post(f"/coach/players/{other['id']}/notes", headers=headers, json={"text": "Buen partido hoy"}).status_code in (404, 422)
    assert client.put(f"/coach/players/{other['id']}/sports", headers=headers, json={"jersey_number": 9}).status_code == 404
    assert client.get(f"/coach/categories/{other['category']['id']}/players", headers=headers).status_code == 404


# ---------- uploads: type, size, real content and server-side name

def test_upload_rejects_wrong_type_fake_content_and_big_files(client, family_a, monkeypatch):
    token = login(client, "3101000001", PARENT_PASSWORD)
    child = family_a["players"][0]["id"]
    url = f"/me/players/{child}/photo"

    pdf = client.post(url, headers=auth(token), files={"photo": ("doc.pdf", io.BytesIO(b"%PDF-1.4"), "application/pdf")})
    assert pdf.status_code == 400 and "JPG, PNG o WEBP" in pdf.json()["detail"]

    fake_webp = client.post(url, headers=auth(token), files={"photo": ("a.webp", io.BytesIO(b"RIFF0000WAVE"), "image/webp")})
    assert fake_webp.status_code == 400

    monkeypatch.setattr(config, "MAX_UPLOAD_MB", 0.001)  # ~1 KB
    big = client.post(url, headers=auth(token), files={"photo": ("big.png", io.BytesIO(PNG + b"\x00" * 4096), "image/png")})
    assert big.status_code == 400 and "MB" in big.json()["detail"]


def test_upload_ignores_the_file_name_sent_by_the_user(client, family_a):
    from database import SessionLocal
    from models import Player

    token = login(client, "3101000001", PARENT_PASSWORD)
    child = family_a["players"][0]["id"]
    response = client.post(f"/me/players/{child}/photo", headers=auth(token),
                           files={"photo": ("../../etc/passwd.png", io.BytesIO(PNG), "image/png")})
    assert response.status_code == 200
    with SessionLocal() as session:
        key = session.get(Player, child).photo_key
    assert re.fullmatch(rf"players/{child}/[0-9a-f]{{32}}\.png", key)


# ---------- security headers and CORS

def test_api_sends_security_headers(client, family_a):
    token = login(client, "3101000001", PARENT_PASSWORD)
    response = client.get("/me/players", headers=auth(token))
    assert response.headers["X-Content-Type-Options"] == "nosniff"
    assert response.headers["X-Frame-Options"] == "DENY"
    assert "default-src 'none'" in response.headers["Content-Security-Policy"]
    assert response.headers["Cache-Control"] == "no-store"  # personal data
    assert "Content-Security-Policy" not in client.get("/docs").headers  # Swagger needs its CDN assets


def test_cors_rejects_vercel_preview_urls(client):
    preview = client.options("/health", headers={"Origin": "https://atletico-sucre-git-x.vercel.app",
                                                 "Access-Control-Request-Method": "GET"})
    assert "access-control-allow-origin" not in preview.headers


# ---------- /health for the keep-alive monitor

def test_health_is_light_and_quiet(client, caplog, monkeypatch):
    import logging

    import main

    calls = []
    monkeypatch.setitem(main._health, "db_checked", 0.0)
    real_connect = main.engine.connect
    monkeypatch.setattr(main.engine, "connect", lambda *a, **k: calls.append(1) or real_connect(*a, **k))
    caplog.set_level(logging.INFO, logger="atletico.api")
    for _ in range(30):
        assert client.get("/health").json() == {"status": "ok"}
    assert client.head("/health").status_code == 200
    assert len(calls) == 1  # one tiny database ping, not one per visit
    api_lines = [r.getMessage() for r in caplog.records if r.name == "atletico.api"]
    assert not any("/health" in line for line in api_lines)  # no log line per visit

    # Never limited (the monitor calls it all day)
    for _ in range(200):
        assert client.get("/health").status_code == 200


def test_uvicorn_access_log_hides_health():
    import logging

    import main

    record = logging.LogRecord("uvicorn.access", logging.INFO, "", 0, '%s - "%s %s HTTP/%s" %d',
                               ("1.2.3.4", "GET", "/health", "1.1", 200), None)
    assert main._SkipHealthAccessLog().filter(record) is False
    record.args = ("1.2.3.4", "GET", "/public/club", "1.1", 200)
    assert main._SkipHealthAccessLog().filter(record) is True

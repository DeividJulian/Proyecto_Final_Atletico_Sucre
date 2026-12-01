"""Fase 9: attempt limits, session/role checks on every private route and upload validation."""
import io
import re

import pytest

import config
from conftest import COACH_EMAIL, COACH_PASSWORD, PARENT_PASSWORD, auth, login
from main import app
from services.rate_limit import LOGIN_BY_EMAIL, RateLimiter, client_ip

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
PRIVATE_PREFIXES = ("/me", "/coach", "/admin")


# ---------- attempt limits

def test_login_is_blocked_after_five_failures_with_spanish_message(client, family_a):
    for _ in range(5):
        response = client.post("/auth/login", json={"email": "padre.a@test.com", "password": "Equivocada1"})
        assert response.status_code == 401
    blocked = client.post("/auth/login", json={"email": "padre.a@test.com", "password": PARENT_PASSWORD})
    assert blocked.status_code == 429
    assert "Demasiados intentos" in blocked.json()["detail"] and "minutos" in blocked.json()["detail"]
    assert int(blocked.headers["Retry-After"]) > 0
    # Another account from the same IP still works (the IP limit is higher)
    assert client.post("/auth/login", json={"email": COACH_EMAIL, "password": COACH_PASSWORD}).status_code == 200


def test_successful_login_clears_the_email_counter(client, family_a):
    for _ in range(4):
        client.post("/auth/login", json={"email": "padre.a@test.com", "password": "Equivocada1"})
    login(client, "padre.a@test.com", PARENT_PASSWORD)
    for _ in range(4):
        assert client.post("/auth/login", json={"email": "padre.a@test.com", "password": "Equivocada1"}).status_code == 401


def test_login_is_limited_by_ip_across_emails(client):
    for index in range(20):
        client.post("/auth/login", json={"email": f"nadie{index}@test.com", "password": "Equivocada1"})
    response = client.post("/auth/login", json={"email": "otro@test.com", "password": "Equivocada1"})
    assert response.status_code == 429


def test_forgot_password_is_limited_per_email(client, family_a):
    for _ in range(3):
        assert client.post("/auth/password/forgot", json={"email": "padre.a@test.com"}).status_code == 200
    blocked = client.post("/auth/password/forgot", json={"email": "padre.a@test.com"})
    assert blocked.status_code == 429 and "Ya pediste varios códigos" in blocked.json()["detail"]
    # Unknown emails are limited too (same answer, does not reveal accounts)
    for _ in range(3):
        client.post("/auth/password/forgot", json={"email": "nadie@test.com"})
    assert client.post("/auth/password/forgot", json={"email": "nadie@test.com"}).status_code == 429


def test_limiter_window_expires():
    now = [0.0]
    limiter = RateLimiter(clock=lambda: now[0])
    for _ in range(LOGIN_BY_EMAIL.limit):
        limiter.hit(LOGIN_BY_EMAIL, "a@test.com")
    assert limiter.retry_after(LOGIN_BY_EMAIL, "a@test.com") > 0
    now[0] += LOGIN_BY_EMAIL.window_seconds + 1
    assert limiter.retry_after(LOGIN_BY_EMAIL, "a@test.com") == 0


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
    parent = login(client, "padre.a@test.com", PARENT_PASSWORD)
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
    parent = login(client, "padre.a@test.com", PARENT_PASSWORD)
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
    token = login(client, "padre.a@test.com", PARENT_PASSWORD)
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

    token = login(client, "padre.a@test.com", PARENT_PASSWORD)
    child = family_a["players"][0]["id"]
    response = client.post(f"/me/players/{child}/photo", headers=auth(token),
                           files={"photo": ("../../etc/passwd.png", io.BytesIO(PNG), "image/png")})
    assert response.status_code == 200
    with SessionLocal() as session:
        key = session.get(Player, child).photo_key
    assert re.fullmatch(rf"players/{child}/[0-9a-f]{{32}}\.png", key)


# ---------- security headers and CORS

def test_api_sends_security_headers(client, family_a):
    token = login(client, "padre.a@test.com", PARENT_PASSWORD)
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

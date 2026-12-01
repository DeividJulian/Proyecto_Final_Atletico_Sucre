"""Password recovery verified by WhatsApp (reverse verification, the bot never sends messages)."""
import hashlib
import hmac
import json
import logging
from datetime import timedelta

import pytest

import config
from conftest import PARENT_PASSWORD, login
from database import SessionLocal
from models import PasswordRecovery

APP_SECRET = "app-secret-de-prueba"
VERIFY_TOKEN = "token-de-verificacion"
BOT = "573001112233"


@pytest.fixture
def bot(monkeypatch):
    monkeypatch.setattr(config, "WHATSAPP_APP_SECRET", APP_SECRET)
    monkeypatch.setattr(config, "WHATSAPP_VERIFY_TOKEN", VERIFY_TOKEN)
    monkeypatch.setattr(config, "WHATSAPP_BOT_NUMBER", BOT)


def _deliver(client, sender: str, text: str, secret: str = APP_SECRET):
    """What Meta sends to the webhook for one incoming text message."""
    body = json.dumps({
        "object": "whatsapp_business_account",
        "entry": [{"id": "1", "changes": [{"field": "messages", "value": {
            "messaging_product": "whatsapp",
            "metadata": {"display_phone_number": BOT, "phone_number_id": "99"},
            "messages": [{"from": sender, "id": "wamid.1", "timestamp": "1", "type": "text", "text": {"body": text}}],
        }}]}],
    }).encode()
    signature = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
    return client.post("/webhooks/whatsapp", content=body,
                       headers={"Content-Type": "application/json", "X-Hub-Signature-256": signature})


def _start(client, phone="3101000001"):
    response = client.post("/auth/password/whatsapp-start", json={"phone": phone})
    assert response.status_code == 200, response.text
    return response.json()


def test_without_whatsapp_variables_the_old_method_stays(client, family_a):
    assert client.get("/auth/password/methods").json() == {"whatsapp_bot": False}
    assert client.post("/auth/password/whatsapp-start", json={"phone": "3101000001"}).status_code == 404
    assert client.get("/webhooks/whatsapp", params={"hub.mode": "subscribe"}).status_code == 404


def test_meta_webhook_verification(client, bot):
    ok = client.get("/webhooks/whatsapp", params={"hub.mode": "subscribe", "hub.verify_token": VERIFY_TOKEN,
                                                  "hub.challenge": "12345"})
    assert ok.status_code == 200 and ok.text == "12345"
    bad = client.get("/webhooks/whatsapp", params={"hub.mode": "subscribe", "hub.verify_token": "otro",
                                                   "hub.challenge": "1"})
    assert bad.status_code == 403


def test_full_flow_message_from_the_account_phone(client, family_a, bot):
    assert client.get("/auth/password/methods").json() == {"whatsapp_bot": True}
    started = _start(client, "310 100 0001")
    assert len(started["code"]) == 6 and started["expires_in"] == 600
    assert started["whatsapp_url"] == f"https://wa.me/{BOT}?text=RECUPERAR%20{started['code']}"

    status = client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()
    assert status == {"status": "pending", "reset_token": None}

    assert _deliver(client, "573101000001", f"recuperar {started['code']}").json()["verified"] == 1
    verified = client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()
    assert verified["status"] == "verified" and verified["reset_token"]
    # The token is delivered only once
    again = client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()
    assert again == {"status": "used", "reset_token": None}

    reset = client.post("/auth/password/whatsapp-reset",
                        json={"reset_token": verified["reset_token"], "new_password": "NuevaClave2027"})
    assert reset.status_code == 200
    assert login(client, "3101000001", "NuevaClave2027")
    # Single use
    reuse = client.post("/auth/password/whatsapp-reset",
                        json={"reset_token": verified["reset_token"], "new_password": "OtraClave2027"})
    assert reuse.status_code == 400


def test_message_from_another_number_does_not_verify(client, family_a, family_b, bot):
    started = _start(client)
    assert _deliver(client, "573101000002", f"RECUPERAR {started['code']}").json()["verified"] == 0
    status = client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()
    assert status["status"] == "pending"
    for _ in range(4):  # after 5 wrong senders the code dies
        _deliver(client, "573101000002", f"RECUPERAR {started['code']}")
    assert _deliver(client, "573101000001", f"RECUPERAR {started['code']}").json()["verified"] == 0


def test_invalid_signature_is_rejected(client, family_a, bot):
    started = _start(client)
    response = _deliver(client, "573101000001", f"RECUPERAR {started['code']}", secret="otro-secreto")
    assert response.status_code == 401
    status = client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()
    assert status["status"] == "pending"


def test_unknown_phone_gets_the_same_answer_but_never_verifies(client, bot):
    started = _start(client, "3159998888")
    assert set(started) == {"request_id", "code", "whatsapp_url", "expires_in"}
    assert _deliver(client, "573159998888", f"RECUPERAR {started['code']}").json()["verified"] == 0


def test_expired_code_and_other_messages(client, family_a, bot):
    started = _start(client)
    with SessionLocal() as session:
        recovery = session.query(PasswordRecovery).one()
        assert started["code"] not in recovery.code_hash  # stored hashed
        recovery.expires_at = recovery.expires_at - timedelta(minutes=11)
        session.commit()
    assert _deliver(client, "573101000001", f"RECUPERAR {started['code']}").json()["verified"] == 0
    assert client.post("/auth/password/whatsapp-status", json={"request_id": started["request_id"]}).json()["status"] == "expired"
    assert _deliver(client, "573101000001", "Hola, buenos días").json()["verified"] == 0


def test_start_is_rate_limited_per_phone(client, family_a, bot):
    for _ in range(3):
        _start(client)
    blocked = client.post("/auth/password/whatsapp-start", json={"phone": "3101000001"})
    assert blocked.status_code == 429


def test_log_has_no_phone_nor_code(client, family_a, bot, caplog):
    caplog.set_level(logging.INFO)
    started = _start(client)
    _deliver(client, "573101000001", f"RECUPERAR {started['code']}")
    text = caplog.text
    assert started["code"] not in text and "3101000001" not in text
    assert "verified by WhatsApp" in text
    assert login(client, "3101000001", PARENT_PASSWORD)  # nothing changes until the reset

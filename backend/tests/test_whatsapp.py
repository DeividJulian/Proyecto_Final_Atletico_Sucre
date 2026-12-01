"""WhatsApp instead of email: enrollment notices, payment reminders, templates and payments received by WhatsApp."""
from datetime import date, datetime, timezone
from urllib.parse import unquote

from conftest import auth
from database import SessionLocal
from models import Player
from services.reminders import ReminderService


def _approve(client, admin_token, player_id):
    response = client.post(f"/admin/enrollments/{player_id}/approve", headers=auth(admin_token))
    assert response.status_code == 200


def test_enrollment_notice_by_whatsapp(client, family_a, admin_token):
    child, other = family_a["players"]
    assert client.get(f"/admin/enrollments/{child['id']}/whatsapp", headers=auth(admin_token)).status_code == 409

    _approve(client, admin_token, child["id"])
    approved = client.get(f"/admin/enrollments/{child['id']}/whatsapp", headers=auth(admin_token)).json()
    assert approved["whatsapp_url"].startswith("https://wa.me/573101000001?text=")
    assert "fue aprobada" in approved["text"] and "Mateo" in approved["text"] and "$65.000" in approved["text"]

    client.post(f"/admin/enrollments/{other['id']}/reject", headers=auth(admin_token), json={"reason": "Falta el registro civil"})
    rejected = client.get(f"/admin/enrollments/{other['id']}/whatsapp", headers=auth(admin_token)).json()
    assert "Falta el registro civil" in rejected["text"]


def test_templates_are_editable_and_unknown_placeholders_do_not_break(client, family_a, admin_token):
    settings = client.get("/admin/settings", headers=auth(admin_token)).json()
    assert "{nino}" in settings["template_defaults"]["template_enrollment_approved"]
    settings.pop("template_defaults")
    settings["template_enrollment_approved"] = "Listo {acudiente}: {nino} entra a {categoria}. {campo_que_no_existe}"
    assert client.put("/admin/settings", headers=auth(admin_token), json=settings).status_code == 200

    child = family_a["players"][0]
    _approve(client, admin_token, child["id"])
    text = client.get(f"/admin/enrollments/{child['id']}/whatsapp", headers=auth(admin_token)).json()["text"]
    assert text == "Listo Andrés: Mateo entra a Categoría 2014-2015. {campo_que_no_existe}"


def _approved_months_ago(player_id: int) -> None:
    """Fixed approval date (December 2026 is the grace month) so the test dates of 2027 give stable results."""
    with SessionLocal() as session:
        player = session.get(Player, player_id)
        player.approved_at = datetime(2026, 12, 15, tzinfo=timezone.utc)
        session.commit()


def test_reminders_upcoming_and_overdue(client, family_a, admin_token):
    child = family_a["players"][0]
    _approve(client, admin_token, child["id"])
    _approved_months_ago(child["id"])

    with SessionLocal() as session:
        # 3 Feb 2027: January is overdue (due day 5) and February is due in 2 days
        items = ReminderService(session).list(today=date(2027, 2, 3))
    kinds = {item.kind: item for item in items}
    assert set(kinds) == {"overdue", "upcoming"}
    overdue, upcoming = kinds["overdue"], kinds["upcoming"]
    assert overdue.period_label == "enero de 2027"
    assert overdue.amount == 65000 + 20000  # January + the enrollment fee not paid yet
    assert upcoming.detail == "vence el 5 de febrero"
    text = unquote(upcoming.whatsapp_url)
    assert "Andrés" in text and "Mateo" in text and "$65.000" in text and "efectivo" in text

    with SessionLocal() as session:
        # 20 Feb: nothing is "upcoming" any more
        assert {i.kind for i in ReminderService(session).list(today=date(2027, 2, 20))} == {"overdue"}


def test_reminder_marked_as_sent_today(client, family_a, admin_token):
    child = family_a["players"][0]
    _approve(client, admin_token, child["id"])
    _approved_months_ago(child["id"])
    with SessionLocal() as session:
        service = ReminderService(session)
        key = service.list(today=date(2027, 2, 3))[0].key
        from repositories import UserRepository

        admin = UserRepository(session).admins()[0]
        service.mark_sent(admin, key, today=date(2027, 2, 3))
        service.mark_sent(admin, key, today=date(2027, 2, 3))  # twice: no duplicate
        assert next(i for i in service.list(today=date(2027, 2, 3)) if i.key == key).sent_today is True
        assert next(i for i in service.list(today=date(2027, 2, 4)) if i.key == key).sent_today is False


def test_reminders_endpoint_and_rejected_receipt(client, family_a, admin_token):
    child = family_a["players"][0]
    _approve(client, admin_token, child["id"])
    # The parent reports the enrollment fee and the admin rejects the receipt
    from conftest import PARENT_PASSWORD, login

    token = login(client, "3101000001", PARENT_PASSWORD)
    import io

    png = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
    payment = client.post(f"/me/players/{child['id']}/payments", headers=auth(token), data={
        "concept": "enrollment", "amount": "20000", "method": "nequi", "paid_on": date.today().isoformat()},
        files={"receipt": ("c.png", io.BytesIO(png), "image/png")}).json()
    client.post(f"/admin/payments/{payment['id']}/reject", headers=auth(admin_token), json={"reason": "La foto no se ve"})

    items = client.get("/admin/reminders", headers=auth(admin_token)).json()
    rejected = [i for i in items if i["kind"] == "rejected"]
    assert len(rejected) == 1 and "La foto no se ve" in unquote(rejected[0]["whatsapp_url"])

    sent = client.post("/admin/reminders/sent", headers=auth(admin_token), json={"key": rejected[0]["key"]})
    assert sent.status_code == 204
    again = client.get("/admin/reminders", headers=auth(admin_token)).json()
    assert next(i for i in again if i["key"] == rejected[0]["key"])["sent_today"] is True
    assert client.post("/admin/reminders/sent", headers=auth(admin_token), json={"key": "nada"}).status_code == 422

    # Paying again for the same concept closes the rejected reminder
    client.post("/admin/payments", headers=auth(admin_token), json={
        "player_id": child["id"], "concept": "enrollment", "amount": 20000, "method": "nequi",
        "paid_on": date.today().isoformat()})
    assert not [i for i in client.get("/admin/reminders", headers=auth(admin_token)).json() if i["kind"] == "rejected"]


def test_admin_registers_payment_received_by_whatsapp(client, family_a, admin_token):
    child = family_a["players"][0]
    _approve(client, admin_token, child["id"])
    today = date.today()
    response = client.post("/admin/payments", headers=auth(admin_token), json={
        "player_id": child["id"], "concept": "monthly", "period_year": today.year, "period_month": today.month,
        "amount": 65000, "method": "nequi", "paid_on": today.isoformat(), "reference_number": "WhatsApp"})
    assert response.status_code == 201
    assert response.json()["status"] == "verified" and response.json()["method"] == "nequi"

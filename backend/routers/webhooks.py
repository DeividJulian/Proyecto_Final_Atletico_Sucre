"""WhatsApp Cloud API webhook (Meta). Only reads incoming messages; the bot never answers (no cost).

GET  /webhooks/whatsapp  verification when the webhook is configured in Meta (hub.verify_token)
POST /webhooks/whatsapp  incoming messages, signed with the App Secret (X-Hub-Signature-256)

It always answers 200 to valid deliveries, so Meta does not retry messages that are not for us.
"""
import hmac
import json
import logging

from fastapi import APIRouter, Depends, Query, Request, Response
from fastapi.responses import PlainTextResponse
from sqlalchemy.orm import Session

import config
from database import get_db
from services.errors import Forbidden, NotFound, Unauthorized
from services.recovery import RecoveryService, verify_signature

logger = logging.getLogger("atletico.webhooks")
router = APIRouter(prefix="/webhooks", tags=["webhooks"])


@router.get("/whatsapp", response_class=PlainTextResponse, summary="Verificación del webhook (Meta)")
def verify(
    mode: str = Query(default="", alias="hub.mode"),
    token: str = Query(default="", alias="hub.verify_token"),
    challenge: str = Query(default="", alias="hub.challenge"),
):
    if not config.whatsapp_bot_enabled():
        raise NotFound("El bot de WhatsApp no está configurado.")
    if mode == "subscribe" and hmac.compare_digest(token, config.WHATSAPP_VERIFY_TOKEN):
        logger.info("WhatsApp webhook verified by Meta")
        return PlainTextResponse(challenge[:200])
    raise Forbidden("Token de verificación incorrecto.")


@router.post("/whatsapp", status_code=200, summary="Mensajes entrantes (Meta)")
async def incoming(request: Request, db: Session = Depends(get_db)):
    if not config.whatsapp_bot_enabled():
        raise NotFound("El bot de WhatsApp no está configurado.")
    raw = await request.body()
    if not verify_signature(raw, request.headers.get("x-hub-signature-256")):
        logger.warning("WhatsApp webhook with an invalid signature")
        raise Unauthorized("Firma inválida.")
    try:
        payload = json.loads(raw)
    except ValueError:
        return Response(status_code=200)

    service = RecoveryService(db)
    verified = 0
    for entry in payload.get("entry", []) if isinstance(payload, dict) else []:
        for change in entry.get("changes", []):
            value = change.get("value") or {}
            for message in value.get("messages", []) or []:
                if message.get("type") != "text":
                    continue
                if service.handle_message(str(message.get("from", "")), (message.get("text") or {}).get("body", "")):
                    verified += 1
    return {"received": True, "verified": verified}

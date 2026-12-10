"""Audit logging service and middleware for tracking sensitive operations."""
import json
import logging
from datetime import datetime
from typing import Any

from fastapi import Request
from sqlalchemy.orm import Session

from models import AuditLog, User
from services.rate_limit import client_ip

logger = logging.getLogger("atletico.audit")


def log_audit(
    session: Session,
    user: User | None,
    action: str,
    entity_type: str,
    entity_id: int | None = None,
    old_value: dict[str, Any] | None = None,
    new_value: dict[str, Any] | None = None,
    ip_address: str | None = None,
    user_agent: str | None = None,
) -> None:
    """Record an audit log entry. Never raises; failures are logged silently."""
    try:
        entry = AuditLog(
            user_id=user.id if user else None,
            action=action,
            entity_type=entity_type,
            entity_id=entity_id,
            old_value=json.dumps(old_value, ensure_ascii=False) if old_value else None,
            new_value=json.dumps(new_value, ensure_ascii=False) if new_value else None,
            ip_address=ip_address,
            user_agent=user_agent,
            created_at=datetime.now(datetime.utcnow().tzinfo or datetime.utcnow().replace(tzinfo=None).tzinfo),
        )
        session.add(entry)
        session.flush()
    except Exception as exc:  # pragma: no cover - audit must never break the request
        logger.warning("Audit log failed: %s", exc)


def extract_json_changes(request: Request, response_body: bytes | None) -> tuple[dict | None, dict | None]:
    """Try to extract old/new values from request/response for common endpoints."""
    path = request.url.path
    method = request.method

    if method not in ("POST", "PUT", "PATCH", "DELETE"):
        return None, None

    # Parse request body for new_value
    new_value = None
    if hasattr(request, "_audit_body"):
        try:
            new_value = json.loads(request._audit_body.decode())
        except Exception:
            new_value = {"raw": request._audit_body.decode()[:500]}

    # Parse response body for old_value (not available here, would need before/after)
    old_value = None

    return old_value, new_value
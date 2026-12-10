"""Attempt limits for login and registration (brute force protection).

Sliding window kept in memory: Render runs a single instance of the API, so memory is enough and needs no Redis.
Each rule counts attempts per key (client IP and phone). When a key passes its limit, the request gets a 429
with a clear message in Spanish and the Retry-After header.
"""
import math
import threading
import time
from collections import deque
from dataclasses import dataclass

from fastapi import Request

from services.errors import DomainError


class TooManyRequests(DomainError):
    status_code = 429

    def __init__(self, detail: str, retry_after: int):
        super().__init__(detail)
        self.retry_after = retry_after


@dataclass(frozen=True)
class Rule:
    name: str
    limit: int
    window_seconds: int


# Login: counts failed attempts only (a correct login clears the phone counter)
LOGIN_BY_PHONE = Rule("login-phone", limit=5, window_seconds=15 * 60)
LOGIN_BY_IP = Rule("login-ip", limit=20, window_seconds=15 * 60)
REGISTER_BY_IP = Rule("register-ip", limit=10, window_seconds=60 * 60)
JERSEYS_BY_IP = Rule("jerseys-ip", limit=120, window_seconds=15 * 60)  # free jersey numbers (public)
# Password recovery verified by WhatsApp
RECOVERY_START_BY_PHONE = Rule("recovery-start-phone", limit=3, window_seconds=60 * 60)
RECOVERY_START_BY_IP = Rule("recovery-start-ip", limit=10, window_seconds=60 * 60)
RECOVERY_STATUS_BY_IP = Rule("recovery-status-ip", limit=400, window_seconds=15 * 60)  # polling every 3 s
RECOVERY_RESET_BY_IP = Rule("recovery-reset-ip", limit=10, window_seconds=15 * 60)
# Admin write operations (per user from JWT)
ADMIN_WRITE_BY_USER = Rule("admin-write-user", limit=60, window_seconds=60)  # 60 writes/min per admin
ADMIN_WRITE_BY_IP = Rule("admin-write-ip", limit=200, window_seconds=60 * 60)  # 200/hour per IP
# Coach write operations (per user from JWT)
COACH_WRITE_BY_USER = Rule("coach-write-user", limit=120, window_seconds=60)  # 120 writes/min per coach
COACH_WRITE_BY_IP = Rule("coach-write-ip", limit=300, window_seconds=60 * 60)  # 300/hour per IP


def _wait_text(seconds: int) -> str:
    minutes = max(1, math.ceil(seconds / 60))
    return "1 minuto" if minutes == 1 else f"{minutes} minutos"


class RateLimiter:
    def __init__(self, clock=time.time):
        """clock: wall-clock seconds, so a hit can be compared with a password change saved in the database."""
        self._clock = clock
        self._hits: dict[tuple[str, str], deque[float]] = {}
        self._lock = threading.Lock()

    def _bucket(self, rule: Rule, key: str, now: float) -> deque[float]:
        bucket = self._hits.setdefault((rule.name, key), deque())
        while bucket and bucket[0] <= now - rule.window_seconds:
            bucket.popleft()
        return bucket

    def retry_after(self, rule: Rule, key: str) -> int:
        """Seconds until the key may try again (0 = allowed now)."""
        with self._lock:
            now = self._clock()
            bucket = self._bucket(rule, key, now)
            if len(bucket) < rule.limit:
                return 0
            return max(1, math.ceil(bucket[0] + rule.window_seconds - now))

    def first_hit(self, rule: Rule, key: str) -> float | None:
        """Time of the oldest hit still counted for the key (None when there is none)."""
        with self._lock:
            bucket = self._bucket(rule, key, self._clock())
            return bucket[0] if bucket else None

    def hit(self, rule: Rule, key: str) -> None:
        with self._lock:
            self._bucket(rule, key, self._clock()).append(self._clock())

    def reset(self, rule: Rule, key: str) -> None:
        with self._lock:
            self._hits.pop((rule.name, key), None)

    def clear(self) -> None:
        with self._lock:
            self._hits.clear()

    def check(self, message: str, *pairs: tuple[Rule, str]) -> None:
        """Raises 429 if any (rule, key) already reached its limit."""
        wait = max((self.retry_after(rule, key) for rule, key in pairs if key), default=0)
        if wait:
            raise TooManyRequests(f"{message} Intenta de nuevo en {_wait_text(wait)}.", retry_after=wait)


limiter = RateLimiter()


def client_ip(request: Request) -> str:
    """Real client IP behind Render's proxy (Cloudflare sets CF-Connecting-IP; clients cannot forge it)."""
    for header in ("cf-connecting-ip", "true-client-ip"):
        value = request.headers.get(header)
        if value:
            return value.strip()
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "unknown"

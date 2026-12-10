"""Dependency Injection: how each service gets its collaborators.

Routers ask FastAPI for a service (Depends(get_family_service)); the service receives the DB session,
the category strategy and the file storage from here. Tests can replace any of these with
app.dependency_overrides without touching the services.
"""
from fastapi import Depends, Request
from sqlalchemy.orm import Session

from database import get_db
from services.accounts import AccountService
from services.auth import AuthService
from services.category_strategy import CategoryStrategy, get_category_strategy
from services.coaching import CoachingService
from services.content import CoachService, NewsService, ReleaseService, SettingsService
from services.enrollment import EnrollmentService
from services.families import FamilyService
from services.gallery import GalleryService
from services.payments import PaymentService
from services.reminders import ReminderService
from services.risk import RiskService
from services.rate_limit import ADMIN_WRITE_BY_USER, ADMIN_WRITE_BY_IP, COACH_WRITE_BY_USER, COACH_WRITE_BY_IP, limiter, client_ip
from services.stats import StatsService
from services.storage import FileStorage, get_storage


def strategy_dep() -> CategoryStrategy:
    return get_category_strategy()


def storage_dep() -> FileStorage:
    return get_storage()


def get_auth_service(db: Session = Depends(get_db), strategy: CategoryStrategy = Depends(strategy_dep)) -> AuthService:
    return AuthService(db, strategy)


def get_family_service(
    db: Session = Depends(get_db),
    strategy: CategoryStrategy = Depends(strategy_dep),
    storage: FileStorage = Depends(storage_dep),
) -> FamilyService:
    return FamilyService(db, strategy, storage)


def get_payment_service(db: Session = Depends(get_db), storage: FileStorage = Depends(storage_dep)) -> PaymentService:
    return PaymentService(db, storage)


def get_coaching_service(db: Session = Depends(get_db)) -> CoachingService:
    return CoachingService(db)


def get_enrollment_service(db: Session = Depends(get_db)) -> EnrollmentService:
    return EnrollmentService(db)


def get_account_service(db: Session = Depends(get_db)) -> AccountService:
    return AccountService(db)


def get_reminder_service(db: Session = Depends(get_db)) -> ReminderService:
    return ReminderService(db)


def get_stats_service(db: Session = Depends(get_db), storage: FileStorage = Depends(storage_dep)) -> StatsService:
    return StatsService(db, storage)


def get_coach_service(db: Session = Depends(get_db)) -> CoachService:
    return CoachService(db)


def get_news_service(db: Session = Depends(get_db)) -> NewsService:
    return NewsService(db)


def get_release_service(db: Session = Depends(get_db)) -> ReleaseService:
    return ReleaseService(db)


def get_settings_service(db: Session = Depends(get_db)) -> SettingsService:
    return SettingsService(db)


def get_risk_service(db: Session = Depends(get_db), storage: FileStorage = Depends(storage_dep)) -> RiskService:
    return RiskService(db, storage)


def get_gallery_service(db: Session = Depends(get_db), storage: FileStorage = Depends(storage_dep)) -> GalleryService:
    return GalleryService(db, storage)


# ---------- rate limiting for write endpoints

def admin_write_rate_limit(request: Request):
    """Rate limit for admin write operations (per user and per IP)."""
    user = getattr(request.state, "user", None)
    if user is None:
        return
    user_id = user.id
    limiter.check("Demasiadas operaciones de escritura. Intenta de nuevo en unos minutos.",
                  (ADMIN_WRITE_BY_USER, str(user_id)), (ADMIN_WRITE_BY_IP, client_ip(request)))
    limiter.hit(ADMIN_WRITE_BY_USER, str(user_id))
    limiter.hit(ADMIN_WRITE_BY_IP, client_ip(request))


def coach_write_rate_limit(request: Request):
    """Rate limit for coach write operations (per user and per IP)."""
    user = getattr(request.state, "user", None)
    if user is None:
        return
    user_id = user.id
    limiter.check("Demasiadas operaciones de escritura. Intenta de nuevo en unos minutos.",
                  (COACH_WRITE_BY_USER, str(user_id)), (COACH_WRITE_BY_IP, client_ip(request)))
    limiter.hit(COACH_WRITE_BY_USER, str(user_id))
    limiter.hit(COACH_WRITE_BY_IP, client_ip(request))

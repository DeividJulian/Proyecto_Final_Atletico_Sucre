"""Dependency Injection: how each service gets its collaborators.

Routers ask FastAPI for a service (Depends(get_family_service)); the service receives the DB session,
the category strategy and the file storage from here. Tests can replace any of these with
app.dependency_overrides without touching the services.
"""
from fastapi import Depends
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

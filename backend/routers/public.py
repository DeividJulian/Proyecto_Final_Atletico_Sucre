"""Public endpoints (no session): the information the website and the app show to everybody."""
from datetime import date

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy.orm import Session

from database import get_db
from dependencies import get_gallery_service, get_settings_service
from repositories import (
    AppReleaseRepository,
    CategoryRepository,
    CoachRepository,
    GalleryRepository,
    NewsRepository,
    TrainingSessionRepository,
    VenueRepository,
)
from schemas import (
    JerseyNumbersOut,
    AppReleaseOut,
    CategoryOut,
    CoachOut,
    GalleryItemOut,
    NewsOut,
    PublicClubOut,
    ScheduleItemOut,
    VenueOut,
)
from services.content import SettingsService, coach_out
from services.gallery import GalleryService
from services.category_strategy import get_category_strategy
from services.errors import BadRequest, NotFound
from services.jerseys import JerseyService
from services.rate_limit import JERSEYS_BY_IP, client_ip, limiter
from services.presenters import schedule_item

router = APIRouter(tags=["público"])


@router.get("/public/club", response_model=PublicClubOut, summary="Tarifas, datos de pago, contacto y política de datos")
def club(service: SettingsService = Depends(get_settings_service)):
    return service.public()


@router.get("/public/venues", response_model=list[VenueOut], summary="Sedes activas")
def venues(db: Session = Depends(get_db)):
    return VenueRepository(db).list_active()


@router.get("/public/categories", response_model=list[CategoryOut], summary="Categorías activas")
def categories(db: Session = Depends(get_db)):
    return CategoryRepository(db).list_active()


@router.get("/public/schedule", response_model=list[ScheduleItemOut], summary="Horario semanal de todas las categorías")
def schedule(db: Session = Depends(get_db)):
    active = [c.id for c in CategoryRepository(db).list_active()]
    return [schedule_item(s) for s in TrainingSessionRepository(db).list_by_categories(active)]


@router.get("/public/coaches", response_model=list[CoachOut], summary="Cuerpo técnico")
def coaches(db: Session = Depends(get_db)):
    # The public site never shows which coach has an account
    return [coach_out(c).model_copy(update={"has_account": False, "user_id": None, "phone": None, "account_active": None}) for c in CoachRepository(db).list_public()]


@router.get("/public/news", response_model=list[NewsOut], summary="Noticias publicadas")
def news(db: Session = Depends(get_db)):
    return NewsRepository(db).list_published()


@router.get("/public/news/{slug}", response_model=NewsOut, summary="Una noticia")
def news_item(slug: str, db: Session = Depends(get_db)):
    item = NewsRepository(db).get_by_slug(slug)
    if item is None or not item.is_published:
        raise NotFound("No encontramos esa noticia.")
    return item


@router.get("/public/gallery", response_model=list[GalleryItemOut], summary="Galería")
def gallery(db: Session = Depends(get_db)):
    return GalleryRepository(db).list()


@router.get("/public/gallery/{item_id}/image", summary="Foto de la galería subida desde la app", response_description="La imagen")
def gallery_image(item_id: int, service: GalleryService = Depends(get_gallery_service)):
    return service.image_response(item_id)


@router.get(
    "/app-release",
    response_model=AppReleaseOut | None,
    summary="Versión actual de la app móvil (APK); null mientras no haya ninguna publicada",
)
def app_release(db: Session = Depends(get_db)):
    return AppReleaseRepository(db).current()


@router.get(
    "/public/jersey-numbers",
    response_model=JerseyNumbersOut,
    summary="Números de camiseta disponibles (1 a 100) en una categoría",
    description=(
        "Por categoría (category_id) o por la categoría que tendría un deportista según fecha de nacimiento y sexo "
        "(birth_date + sex), igual que al inscribir. Los números de deportistas pendientes o aprobados no aparecen. "
        "Máximo 120 consultas cada 15 minutos por IP."
    ),
    responses={429: {"description": "Demasiadas consultas"}},
)
def jersey_numbers(
    request: Request,
    db: Session = Depends(get_db),
    category_id: int | None = None,
    birth_date: date | None = None,
    sex: str | None = Query(default=None, pattern="^[MF]$"),
):
    ip = client_ip(request)
    limiter.check("Demasiadas consultas de números.", (JERSEYS_BY_IP, ip))
    limiter.hit(JERSEYS_BY_IP, ip)
    service = JerseyService(db, get_category_strategy())
    if category_id is not None:
        category = CategoryRepository(db).get(category_id)
        if category is None or not category.is_active:
            raise NotFound("Esa categoría no existe.")
    elif birth_date is not None and sex is not None:
        category = service.estimate_category(birth_date, sex)
        if category is None:
            return JerseyNumbersOut(category_id=None, category_name=None, available=[])
    else:
        raise BadRequest("Indica la categoría, o la fecha de nacimiento y el sexo del deportista.")
    return JerseyNumbersOut(category_id=category.id, category_name=category.name, available=service.available(category.id))

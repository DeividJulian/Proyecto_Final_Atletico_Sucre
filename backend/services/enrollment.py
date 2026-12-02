"""Admin approves or rejects new enrollments; also edits players by hand."""
from datetime import datetime, timezone

from sqlalchemy.orm import Session

from enums import EnrollmentStatus
from models import Player, User
from repositories import CategoryRepository, PlayerRepository, SettingsRepository
from schemas import ApproveIn, PlayerAdminUpdate, RejectIn, WhatsAppMessageOut
from services.errors import BadRequest, Conflict, NotFound
from services.jerseys import JerseyService, commit_or_conflict
from services.messages import money, render, template_for, whatsapp_link

class EnrollmentService:
    def __init__(self, session: Session):
        self.session = session
        self.players = PlayerRepository(session)
        self.categories = CategoryRepository(session)
        self.settings = SettingsRepository(session)

    def _player(self, player_id: int) -> Player:
        player = self.players.get(player_id)
        if player is None:
            raise NotFound("No encontramos ese deportista.")
        return player

    def _category(self, category_id: int):
        category = self.categories.get(category_id)
        if category is None:
            raise BadRequest("La categoría indicada no existe.")
        return category

    def pending(self, status: str = EnrollmentStatus.PENDING):
        return self.players.search(status=status)

    def approve(self, admin: User, player_id: int, data: ApproveIn) -> Player:
        player = self._player(player_id)
        if player.enrollment_status == EnrollmentStatus.APPROVED:
            raise Conflict("Esta inscripción ya estaba aprobada.")
        if data.category_id is not None:
            player.category = self._category(data.category_id)
        if player.category is None:
            raise BadRequest("Asigna una categoría antes de aprobar la inscripción.")
        if data.monthly_fee is not None:
            player.monthly_fee = data.monthly_fee
        player.enrollment_status = EnrollmentStatus.APPROVED
        player.rejection_reason = None
        player.approved_by_id = admin.id
        player.approved_at = datetime.now(timezone.utc)
        JerseyService(self.session).check_player(player)  # the category may have changed
        commit_or_conflict(self.session)
        return player

    def reject(self, player_id: int, data: RejectIn) -> Player:
        player = self._player(player_id)
        if player.enrollment_status != EnrollmentStatus.PENDING:
            raise Conflict("Solo se pueden rechazar inscripciones pendientes.")
        player.enrollment_status = EnrollmentStatus.REJECTED
        player.rejection_reason = data.reason
        self.session.commit()
        return player

    def update(self, player_id: int, data: PlayerAdminUpdate) -> Player:
        player = self._player(player_id)
        changes = data.model_dump(exclude_unset=True)
        if "category_id" in changes and changes["category_id"] is not None:
            self._category(changes["category_id"])
        if "document_number" in changes:
            changes.pop("document_number")
        for field, value in changes.items():
            setattr(player, field, value)
        if player.enrollment_status == EnrollmentStatus.APPROVED and player.approved_at is None:
            player.approved_at = datetime.now(timezone.utc)
        # New category or status (or number): the number must still be free there
        JerseyService(self.session).check_player(player)
        commit_or_conflict(self.session)
        return player

    def whatsapp_notice(self, player_id: int) -> WhatsAppMessageOut:
        """Message for the guardian after approving or rejecting (the admin sends it from WhatsApp)."""
        player = self._player(player_id)
        if player.enrollment_status == EnrollmentStatus.APPROVED:
            name = "template_enrollment_approved"
        elif player.enrollment_status == EnrollmentStatus.REJECTED:
            name = "template_enrollment_rejected"
        else:
            raise Conflict("La inscripción todavía no está aprobada ni rechazada.")
        text = render(
            template_for(self.settings.get_or_create(), name),
            acudiente=player.guardian.first_names,
            nino=player.first_names,
            nino_completo=player.full_name,
            categoria=player.category.name if player.category else "por asignar",
            valor=money(player.monthly_fee),
            motivo=player.rejection_reason or "",
        )
        return WhatsAppMessageOut(text=text, whatsapp_url=whatsapp_link(player.guardian.phone, text))

"""Payment reminders by WhatsApp (wa.me links, no paid API): the admin opens each one and presses Send.

Three kinds:
- upcoming: the current month is unpaid and the due day is 3 days away or less;
- overdue: months unpaid after the due day (MonthlyDueDayPolicy);
- rejected: a receipt the admin rejected in the last 30 days, not paid again for that period.

Each reminder has a key (kind:player:period). Marking it as sent saves (key, today) so it shows "enviado hoy".
"""
from datetime import date, datetime, timedelta, timezone

from sqlalchemy.orm import Session

from enums import EnrollmentStatus, MonthStatus, PaymentStatus, ReminderKind
from models import Payment, Player, ReminderLog, User
from repositories import PaymentRepository, PlayerRepository, ReminderLogRepository, SettingsRepository
from schemas import ReminderOut
from services.errors import NotFound
from services.messages import day_label, money, month_label, payment_options, render, template_for, whatsapp_link
from services.payments import PaymentService

UPCOMING_DAYS = 3
REJECTED_DAYS = 30
ORDER = {ReminderKind.OVERDUE: 0, ReminderKind.REJECTED_PAYMENT: 1, ReminderKind.UPCOMING: 2}


def _aware(moment: datetime) -> datetime:
    return moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)


class ReminderService:
    def __init__(self, session: Session):
        self.session = session
        self.players = PlayerRepository(session)
        self.payments = PaymentRepository(session)
        self.logs = ReminderLogRepository(session)
        self.settings = SettingsRepository(session)
        self.accounts = PaymentService(session, storage=None)

    def list(self, today: date | None = None) -> list[ReminderOut]:
        today = today or date.today()
        settings = self.settings.get_or_create()
        sent = self.logs.keys_sent_on(today)
        items: list[ReminderOut] = []
        for player in self.players.search(status=EnrollmentStatus.APPROVED):
            items.extend(self._for_player(player, settings, today, sent))
        return sorted(items, key=lambda r: (r.sent_today, ORDER[ReminderKind(r.kind)], r.guardian_name))

    def _for_player(self, player: Player, settings, today: date, sent: set[str]) -> list[ReminderOut]:
        account = self.accounts.account(player, today.year, today)
        result = []
        base = {
            "acudiente": player.guardian.first_names,
            "nino": player.first_names,
            "nino_completo": player.full_name,
            "categoria": player.category.name if player.category else "",
            "pago": payment_options(settings),
        }

        if account.overdue_months:
            overdue = [m for m in account.months if m.status == MonthStatus.OVERDUE]
            label = ", ".join(month_label(m.year, m.month) for m in overdue)
            if account.overdue_months > len(overdue):  # also months of previous years
                label = f"{account.overdue_months} mensualidades (hasta {label or 'el año pasado'})"
            key = f"{ReminderKind.OVERDUE}:{player.id}:{today:%Y-%m}"
            text = render(template_for(settings, "template_overdue"), **base, mes=label, valor=money(account.amount_due),
                          meses=str(account.overdue_months))
            detail = f"{account.overdue_months} mes(es) vencido(s)"
            result.append(self._item(key, ReminderKind.OVERDUE, player, label, account.amount_due, detail, text, sent))

        current = next((m for m in account.months if (m.year, m.month) == (today.year, today.month)), None)
        due = date(today.year, today.month, min(settings.due_day, 28))
        if current is not None and current.status == MonthStatus.DUE and 0 <= (due - today).days <= UPCOMING_DAYS:
            label = month_label(today.year, today.month)
            key = f"{ReminderKind.UPCOMING}:{player.id}:{today:%Y-%m}"
            text = render(template_for(settings, "template_upcoming"), **base, mes=label, valor=money(player.monthly_fee),
                          fecha_limite=day_label(due))
            detail = f"vence el {day_label(due)}"
            result.append(self._item(key, ReminderKind.UPCOMING, player, label, player.monthly_fee, detail, text, sent))

        for payment in self._open_rejections(player, today):
            label = month_label(payment.period_year, payment.period_month) if payment.period_month else "la inscripción"
            key = f"{ReminderKind.REJECTED_PAYMENT}:{player.id}:payment-{payment.id}"
            text = render(template_for(settings, "template_rejected_payment"), **base, mes=label,
                          valor=money(payment.amount), motivo=payment.rejection_reason or "el comprobante no es legible")
            detail = f"comprobante rechazado: {payment.rejection_reason or 'sin motivo'}"
            result.append(self._item(key, ReminderKind.REJECTED_PAYMENT, player, label, payment.amount, detail, text, sent))
        return result

    def _open_rejections(self, player: Player, today: date) -> list[Payment]:
        """Rejected in the last 30 days and not reported or paid again for the same period."""
        payments = self.payments.list_by_player(player.id)
        since = datetime.combine(today - timedelta(days=REJECTED_DAYS), datetime.min.time(), tzinfo=timezone.utc)

        def same_period(a: Payment, b: Payment) -> bool:
            return (a.concept, a.period_year, a.period_month) == (b.concept, b.period_year, b.period_month)

        open_items = []
        for payment in payments:
            if payment.status != PaymentStatus.REJECTED or payment.verified_at is None:
                continue
            if _aware(payment.verified_at) < since:
                continue
            retried = any(
                other.id != payment.id and other.status != PaymentStatus.REJECTED and same_period(other, payment)
                for other in payments
            )
            if not retried:
                open_items.append(payment)
        return open_items

    @staticmethod
    def _item(key, kind, player: Player, label, amount, detail, text, sent) -> ReminderOut:
        return ReminderOut(
            key=key,
            kind=kind,
            player_id=player.id,
            player_name=player.full_name,
            category_name=player.category.name if player.category else None,
            guardian_name=player.guardian.full_name,
            guardian_phone=player.guardian.phone,
            period_label=label,
            amount=amount,
            detail=detail,
            sent_today=key in sent,
            whatsapp_url=whatsapp_link(player.guardian.phone, text),
        )

    def mark_sent(self, admin: User, key: str, today: date | None = None) -> None:
        today = today or date.today()
        player_id = int(key.split(":")[1])
        if self.players.get(player_id) is None:
            raise NotFound("No encontramos ese deportista.")
        if self.logs.get_for_day(key, today) is None:
            self.logs.add(ReminderLog(reminder_key=key, player_id=player_id, sent_on=today, sent_by_id=admin.id))
            self.session.commit()

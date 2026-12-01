"""WhatsApp messages of the club (Template Method: the admin edits the text in Ajustes, the data fills it in).

Templates use placeholders between braces. Unknown placeholders are left as they are, so a typo in Ajustes never
breaks the panel. Available placeholders:

{acudiente} {nino} {nino_completo} {categoria} {mes} {valor} {meses} {fecha_limite} {motivo} {pago} {club} {clave}
"""
import secrets
import string
from dataclasses import dataclass
from datetime import date
from urllib.parse import quote

from models import ClubSettings
from phones import wa_number

CLUB_NAME = "Club Atlético Sucre"
MONTHS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre",
          "noviembre", "diciembre"]

DEFAULT_TEMPLATES = {
    "template_upcoming": (
        "Hola {acudiente} 👋, te saludamos del {club}. Te recordamos que la mensualidad de {nino} de {mes} "
        "({valor}) vence el {fecha_limite}. Puedes pagar {pago}. Cuando pagues, envíanos el comprobante por este "
        "chat. ¡Gracias por tu apoyo! ⚽"
    ),
    "template_overdue": (
        "Hola {acudiente}, te saludamos del {club}. Según nuestros registros, {nino} tiene pendiente la "
        "mensualidad de {mes} (total pendiente: {valor}). Puedes pagar {pago}. Si ya pagaste, envíanos el "
        "comprobante por aquí y lo revisamos. ¡Gracias! ⚽"
    ),
    "template_rejected_payment": (
        "Hola {acudiente}, te escribimos del {club}. No pudimos confirmar el comprobante de {nino} de {mes} "
        "({valor}): {motivo}. ¿Nos lo envías de nuevo por este chat? ¡Gracias!"
    ),
    "template_enrollment_approved": (
        "¡Hola {acudiente}! 🎉 La inscripción de {nino} en el {club} fue aprobada. Categoría: {categoria}. "
        "Mensualidad: {valor}. Entra a la plataforma con tu celular y tu contraseña para ver horario, sede y pagos. "
        "¡Bienvenidos a la familia Sucre! ⚽"
    ),
    "template_enrollment_rejected": (
        "Hola {acudiente}, te escribimos del {club}. La inscripción de {nino} no pudo ser aprobada por este "
        "motivo: {motivo}. Escríbenos por aquí y con gusto te ayudamos a resolverlo."
    ),
}

TEMPORARY_PASSWORD_TEMPLATE = (
    "Hola, te escribimos del {club}. Tu clave temporal para entrar a la plataforma es: {clave}\n"
    "Entra con tu número de celular y esta clave; el sistema te pedirá crear una nueva."
)


class _SafeDict(dict):
    def __missing__(self, key: str) -> str:
        return "{" + key + "}"


def money(value: int) -> str:
    return "$" + f"{value:,.0f}".replace(",", ".")


def month_label(year: int, month: int) -> str:
    return f"{MONTHS[month - 1]} de {year}"


def day_label(day: date) -> str:
    return f"{day.day} de {MONTHS[day.month - 1]}"


def payment_options(settings: ClubSettings) -> str:
    if settings.nequi_number:
        holder = f" a nombre de {settings.nequi_holder}" if settings.nequi_holder else ""
        return f"por Nequi al {settings.nequi_number}{holder} o en efectivo en el entrenamiento"
    return "en efectivo en el entrenamiento"


def render(template: str, **values) -> str:
    return template.format_map(_SafeDict(club=CLUB_NAME, **values))


def template_for(settings: ClubSettings, name: str) -> str:
    return (getattr(settings, name, None) or "").strip() or DEFAULT_TEMPLATES[name]


def whatsapp_link(phone: str, text: str) -> str:
    """wa.me link with the text ready to send (the admin presses Send in WhatsApp)."""
    return f"https://wa.me/{wa_number(phone)}?text={quote(text)}"


def share_link(text: str) -> str:
    """wa.me without a number: WhatsApp asks which chat or group to send it to."""
    return f"https://wa.me/?text={quote(text)}"


@dataclass(frozen=True)
class TemporaryPassword:
    password: str
    text: str


def temporary_password() -> TemporaryPassword:
    """10 characters without look-alikes (0/O, 1/l/I), easy to type on a phone, with letters and digits."""
    letters = "abcdefghjkmnpqrstuvwxyz"
    digits = "23456789"
    alphabet = letters + letters.upper() + digits
    while True:
        password = "".join(secrets.choice(alphabet) for _ in range(10))
        if any(c in digits for c in password) and any(c in string.ascii_letters for c in password):
            return TemporaryPassword(password, render(TEMPORARY_PASSWORD_TEMPLATE, clave=password))

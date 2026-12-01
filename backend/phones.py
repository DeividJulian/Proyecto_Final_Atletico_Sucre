"""Colombian mobile numbers: the login identity of every account (padres, profesores y admins).

Accounts store the number as +57XXXXXXXXXX (E.164). The input may come as "321 854 3957", "3218543957",
"+57 321-854-3957" or "573218543957".
"""
import re

INVALID_PHONE = "Escribe un celular colombiano de 10 dígitos que empiece por 3 (por ejemplo 321 854 3957)."


def local_digits(value: str) -> str:
    """'+57 321 854 3957' → '3218543957'. Raises ValueError if it is not a Colombian mobile number."""
    digits = re.sub(r"\D", "", value or "")
    if len(digits) == 12 and digits.startswith("57"):
        digits = digits[2:]
    if not re.fullmatch(r"3\d{9}", digits):
        raise ValueError(INVALID_PHONE)
    return digits


def normalize_phone(value: str) -> str:
    """'321 854 3957' → '+573218543957'."""
    return f"+57{local_digits(value)}"


def try_normalize(value: str | None) -> str | None:
    try:
        return normalize_phone(value or "")
    except ValueError:
        return None


def wa_number(value: str) -> str:
    """Number for wa.me links: '+573218543957' or '3218543957' → '573218543957'."""
    return f"57{local_digits(value)}"

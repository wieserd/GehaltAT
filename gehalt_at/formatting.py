"""Austrian (de_AT) number, currency, percentage, and date formatting helpers."""

from __future__ import annotations

from datetime import date, datetime


MONTH_NAMES_SHORT = [
    "Jän",
    "Feb",
    "Mär",
    "Apr",
    "Mai",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Okt",
    "Nov",
    "Dez",
]


def _format_at_number(value: float, decimals: int = 2) -> str:
    """Formats a number using '.' as thousands separator and ',' as decimal separator."""
    formatted = f"{value:,.{decimals}f}"
    # Swap US ',' and '.' -> use temporary marker
    return formatted.replace(",", "_").replace(".", ",").replace("_", ".")


def format_eur(value: float) -> str:
    """Formats an amount in EUR (de_AT style, e.g. '3.500,00 €' or '-3.500,00 €')."""
    if abs(value) < 0.005:
        value = 0.0
    sign = "-" if value < 0 else ""
    return f"{sign}{_format_at_number(abs(value), 2)} €"


def format_signed_eur(value: float) -> str:
    """Formats an amount with explicit '+' or '-' sign when non-zero."""
    formatted = format_eur(abs(value))
    if value > 0.005:
        return f"+{formatted}"
    if value < -0.005:
        return f"-{formatted}"
    return formatted


def format_signed_if_negative(value: float) -> str:
    """Formats negative values with leading '-', otherwise plain EUR."""
    if value < -0.005:
        return f"-{format_eur(abs(value))}"
    return format_eur(value)


def format_pct(value: float) -> str:
    """Formats a decimal ratio (e.g. 0.1832) as Austrian percentage ('18,32 %')."""
    return f"{_format_at_number(value * 100.0, 2)} %"


def format_days(value: float) -> str:
    """Formats day counts with 0..2 decimal places using comma separator."""
    rounded = round(value, 2)
    if abs(rounded) < 0.005:
        rounded = 0.0
    if abs(rounded - round(rounded)) < 0.005:
        return _format_at_number(round(rounded), 0)
    raw = f"{rounded:.2f}".rstrip("0").rstrip(".")
    if "." in raw:
        whole, frac = raw.split(".", 1)
        return f"{_format_at_number(float(whole), 0)},{frac}"
    return _format_at_number(float(raw), 0)


def format_short_date(d: date | datetime) -> str:
    """Formats a date as 'DD.MM.YYYY'."""
    return d.strftime("%d.%m.%Y")


def month_name(month: int) -> str:
    """Returns short Austrian German month name ('Jän' .. 'Dez')."""
    if 1 <= month <= 12:
        return MONTH_NAMES_SHORT[month - 1]
    return str(month)

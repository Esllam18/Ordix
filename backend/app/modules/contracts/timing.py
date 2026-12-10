from calendar import monthrange
from datetime import date, timedelta


def suggested_end(start: date | None, duration: int | None, unit: str | None, convention: str) -> date | None:
    """Calendar duration only; explicit convention, no assumptions about legal terms."""
    if start is None or duration is None or duration <= 0 or convention not in ("anniversary", "inclusive"):
        return None
    try:
        if unit == "days":
            end = start + timedelta(days=duration)
        elif unit in ("months", "years"):
            target = start.year * 12 + start.month - 1 + duration * (12 if unit == "years" else 1)
            year, month = divmod(target, 12)
            month += 1
            end = date(year, month, min(start.day, monthrange(year, month)[1]))
        else:
            return None
        return end - timedelta(days=1) if convention == "inclusive" else end
    except (ValueError, OverflowError):
        return None

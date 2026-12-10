from datetime import date
from app.modules.contracts.timing import suggested_end


def test_explicit_end_convention():
    start=date(2026,1,1)
    assert suggested_end(start,30,"days","unknown") is None
    assert suggested_end(start,30,"days","anniversary")==date(2026,1,31)
    assert suggested_end(start,30,"days","inclusive")==date(2026,1,30)


def test_calendar_month_end():
    assert suggested_end(date(2026,1,31),1,"months","anniversary")==date(2026,2,28)
    assert suggested_end(date(2024,2,29),1,"years","anniversary")==date(2025,2,28)


def test_missing_and_overflow():
    assert suggested_end(None,1,"months","inclusive") is None
    assert suggested_end(date(2200,1,1),36500,"years","anniversary") is None

from decimal import Decimal as D
import pytest
from app.modules.contracts.quantity_overrun import analyze_item


def test_incremental_not_double_counted():
    r=analyze_item(D("700"),D("25"),D("893"),D("10"),D("14"))
    assert D(r["allowed_qty"])==875
    assert D(r["previous_excess"])==18
    assert D(r["cumulative_excess"])==28
    assert D(r["incremental_excess"])==10
    assert D(r["incremental_exposure"])==140


def test_fractional_limit_no_rounding():
    r=analyze_item(D("70"),D("25"),D(0),D("104"),D("2"))
    assert D(r["allowed_qty"])==D("87.5")
    assert D(r["incremental_excess"])==D("16.5")


def test_unknown_is_not_zero():
    assert analyze_item(None,D(25),D(0),D(19),D(1))["cumulative_excess"] is None
    assert D(analyze_item(D(0),D(25),D(0),D(19),D(1))["cumulative_excess"])==D(19)
    assert analyze_item(D(100),None,D(0),D(200),D(1))["cumulative_excess"] is None
    assert analyze_item(D(100),D(25),None,D(200),D(1))["cumulative_excess"] is None
    with pytest.raises(ValueError):
        analyze_item(D(100),D(25),D(0),D("-1"),D(1))

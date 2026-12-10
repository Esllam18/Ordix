from decimal import Decimal
import pytest
from app.modules.contracts.allocation import allocation, next_status, adjusted_value


def contract(**kw):
    return dict(currency="EGP",amount_basis="before_tax",contract_value=Decimal("1000")) | kw


def order(status, amount, **kw):
    return dict(status=status,current_value=Decimal(amount),currency="EGP",amount_basis="before_tax") | kw


def test_only_committed_orders_count():
    result=allocation(contract(),[order("issued","700"),order("completed","200"),order("draft","600"),order("cancelled","400")])
    assert result["committed_value"]=="900" and result["remaining_value"]=="100"
    assert result["allocated_percent"]=="90.00" and result["included_count"]==2


def test_unknown_and_mixed_basis():
    for c,rows in [(contract(amount_basis="unknown"),[]),(contract(),[order("issued","500",currency="USD")])]:
        result=allocation(c,rows)
        assert result["remaining_value"] is None and result["overrun"] is None


def test_overrun_and_zero_denominator():
    result=allocation(contract(contract_value=Decimal(0)),[order("issued","1")])
    assert result["overrun"] is True and result["allocated_percent"] is None


def test_changes_and_lifecycle():
    assert adjusted_value(Decimal("100.1234"),"increase",Decimal("0.0001"))==Decimal("100.1235")
    with pytest.raises(ValueError):
        adjusted_value(Decimal(1),"decrease",Decimal(2))
    assert next_status("draft","issued") and next_status("issued","completed")
    assert not next_status("issued","cancelled") and not next_status("completed","issued")

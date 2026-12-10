from decimal import Decimal as D
from app.modules.contracts.quantity_ledger import compare_live


ITEM=dict(id="a",code="2-2-5",unit="m",quantity=D(700),tolerance_percent=D(25),rate=D(14),rate_basis="before_tax")


def test_complete_history_and_current_claim():
    r=compare_live([ITEM],["c1"],{"c1":True},{("c1","a"):D(893)},"c2",{"a":D(10)},True)["items"][0]
    assert D(r["previous_excess"])==18
    assert D(r["incremental_excess"])==10
    assert D(r["incremental_exposure"])==140


def test_incomplete_effective_claim_never_zero():
    r=compare_live([ITEM],["c1","c2"],{"c1":True},{("c1","a"):D(893)},"c3",{"a":D(10)},True)["items"][0]
    assert D(r["known_other_quantity"])==893
    assert r["missing_other_claim_count"]==1
    assert r["cumulative_excess"] is None


def test_complete_absence_explicit_zero_and_no_double_count():
    r=compare_live([ITEM],["c1","c2"],{"c1":True,"c2":True},{("c2","a"):D(893)},"c2",{"a":D(893)},True)["items"][0]
    assert D(r["previous_qty"])==0
    assert D(r["cumulative_excess"])==18
    assert D(r["incremental_exposure"])==252


def test_incomplete_current_and_unknown_rate_basis():
    a=compare_live([ITEM],[],{},{},"draft",{"a":D(893)},False)["items"][0]
    assert a["cumulative_qty"] is None
    b=compare_live([{**ITEM,"rate_basis":"unknown"}],["c"],{"c":True},{("c","a"):D(893)})["items"][0]
    assert D(b["cumulative_excess"])==18
    assert b["cumulative_exposure"] is None

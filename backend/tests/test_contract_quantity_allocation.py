from decimal import Decimal as D
from app.modules.contracts.contract_quantity_allocation import catalog_fingerprint, compare_contract_items


ITEM=dict(id="a",code="2-2-5",description="Test",unit="m",quantity=D(460),rate=D(14),rate_basis="before_tax",currency="EGP")
ORDER=dict(id="p",number="1",status="issued",currency="EGP")
LINE=dict(id="i",work_order_id="p",contract_item_id="a",unit="m",quantity=D(700),rate=D(14),rate_basis="before_tax")


def report(items=None,orders=None,lines=None,review=None):
    return compare_contract_items([ITEM] if items is None else items,[ORDER] if orders is None else orders,[LINE] if lines is None else lines,review or {})


def test_known_excess_despite_missing_catalog():
    r=report()["items"][0]
    assert D(r["known_allocated"])==700 and D(r["minimum_excess"])==240
    assert r["allocated_quantity"] is None and r["remaining_quantity"] is None


def test_complete_catalog_and_draft_exclusion():
    r=report(orders=[ORDER,{**ORDER,"id":"draft","status":"draft"}],lines=[LINE,{**LINE,"id":"x","work_order_id":"draft","quantity":D(999)}],review={"p":catalog_fingerprint([LINE])})
    assert r["incomplete_order_count"]==0 and r["draft_order_count"]==1
    assert D(r["items"][0]["remaining_quantity"])==-240


def test_catalog_growth_invalidates_review():
    r=report(lines=[LINE,{**LINE,"id":"new","contract_item_id":"b"}],review={"p":catalog_fingerprint([LINE])})
    assert r["incomplete_order_count"]==1
    assert r["items"][0]["remaining_quantity"] is None


def test_unknown_quantity_and_rate_difference():
    r=report(lines=[{**LINE,"quantity":None,"rate":D(15)}],review={"p":catalog_fingerprint([LINE])})["items"][0]
    assert r["remaining_quantity"] is None and r["unknown_contributions"]==1 and r["rate_difference_count"]==1


def test_no_committed_orders_and_unknown_contract_qty():
    r=report(orders=[],lines=[])["items"][0]
    assert D(r["remaining_quantity"])==460
    r=report(items=[{**ITEM,"quantity":None}],orders=[],lines=[])["items"][0]
    assert r["remaining_quantity"] is None and r["minimum_excess"] is None

from datetime import date, datetime, timezone, timedelta
from decimal import Decimal as D
from app.modules.contracts.predictive import scenario, overview, history_window
from app.modules.contracts.claim_workflow import VERSION
from app.modules.contracts.contract_quantity_allocation import catalog_fingerprint

TODAY=date(2026,12,11)
HISTORY=[(date(2026,m,15),D(100)) for m in (9,10,11)]


def test_full_months_and_current_consumption():
    r=scenario(D(600),HISTORY+[(TODAY,D(100))],TODAY)
    assert r["window_days"]==91
    assert r["remaining"]=="200" and r["days_to_limit"]==61
    assert r["date_to_limit"]=="2027-02-10"


def test_missing_month_and_future_date():
    assert scenario(D(600),HISTORY[:2],TODAY)["state"]=="insufficient_history"
    assert scenario(D(600),HISTORY+[(TODAY+timedelta(days=1),D(1))],TODAY)["state"]=="history_incomplete"
    assert scenario(D(600),HISTORY+[(TODAY,None)],TODAY)["state"]=="history_incomplete"


def test_limit_and_horizon():
    assert scenario(D(300),HISTORY,TODAY)["state"]=="limit_reached"
    r=scenario(D(10000),HISTORY,TODAY)
    assert r["beyond_horizon"] and r["date_to_limit"] is None
    assert history_window(date(2027,1,1))[0][0]==date(2026,10,1)


def test_quantity_review_and_draft_exclusion():
    now=datetime(2026,12,11,tzinfo=timezone.utc)
    contracts=[dict(id="c",status="active")]
    orders=[dict(id="p",contract_id="c",number="P",status="issued",currency="EGP",amount_basis="before_tax",current_value=D(600))]
    claims=[dict(id=str(m),work_order_id="p",status="issued",currency="EGP",claim_date=d,net_value=v,gross_value=v,workflow_version=VERSION,stage_id="technical-review",stage_entered_at=now-timedelta(days=6),workflow_completed_at=None,next_follow_up=None) for m,(d,v) in enumerate(HISTORY)]
    claims.append({**claims[0],"id":"draft","status":"draft","net_value":D(999)})
    item=dict(id="i",work_order_id="p",code="001",unit="m",quantity=D(480),tolerance_percent=D(25))
    lines=[dict(claim_id=c["id"],po_item_id="i",quantity=D(100)) for c in claims if c["status"]=="issued"]
    catalogs={"p":catalog_fingerprint([item])}
    r=overview(contracts,orders,claims,[item],catalogs,{"0":True,"1":True,"2":True},lines,now)
    assert r["financial"][0]["consumed"]=="300"
    assert r["quantities"][0]["consumed"]=="300"
    assert r["stages"][0]["overdue_count"]==4
    r=overview(contracts,orders,claims,[item],catalogs,{"0":True,"1":True},lines,now)
    assert r["quantity_counts"]=={"coverage_incomplete":1} and not r["quantities"]
    assert not overview([{**contracts[0],"status":"suspended"}],orders,claims,[item],catalogs,{},lines,now)["financial"]

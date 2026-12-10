from datetime import datetime,timezone,date,timedelta
from decimal import Decimal as D
from app.modules.contracts.command_center import command_center
from app.modules.contracts.claim_workflow import VERSION
from app.modules.contracts.contract_quantity_allocation import catalog_fingerprint

NOW=datetime(2026,12,10,tzinfo=timezone.utc)
CONTRACT=dict(id="c",contract_number="C",name="Contract",status="active",currency="EGP",amount_basis="before_tax",contract_value=D(1000),original_value=D(1000),opening_difference=D(0),end_date=date(2027,12,10),document_id="d",boq_document_id="b")
ORDER=dict(id="p",contract_id="c",number="P",status="issued",current_value=D(800),currency="EGP",amount_basis="before_tax",end_date=date(2027,12,10),scope_assessment="inside")
CLAIM=dict(id="x",work_order_id="p",number="X",status="issued",currency="EGP",net_value=D(900),gross_value=D(1026),document_id="d",workflow_version=VERSION,stage_id="technical-review",stage_entered_at=NOW-timedelta(days=6),workflow_completed_at=None,next_follow_up=NOW.date())
ITEM=dict(id="i",work_order_id="p",quantity=D(100),tolerance_percent=D(25))


def run(contracts=None,orders=None,claims=None,items=None,catalogs=None,sets=None,totals=None,allowances=None,**kw):
    return command_center([CONTRACT] if contracts is None else contracts,[ORDER] if orders is None else orders,[CLAIM] if claims is None else claims,[ITEM] if items is None else items,catalogs or {},sets or {},totals or {},allowances or {},NOW,**kw)


def test_financial_and_workflow_alerts_and_filter():
    r=run()
    assert r["pipeline"]["overdue"]==1 and r["pipeline"]["follow_up_due"]==1
    assert {"claim_overrun","claim_overdue","quantity_review_incomplete","catalog_incomplete"} <= {a["code"] for a in r["alerts"]}
    assert D(r["claim_metrics"]["groups"][0]["remaining_value"])==-100
    filtered=run(severity="high",entity="claim",limit=1)
    assert filtered["alert_count"]==r["alert_count"] and filtered["filtered_count"]==1
    assert filtered["alerts"][0]["code"]=="claim_overdue"


def test_known_quantity_difference_with_incomplete_review():
    a=run(totals={"i":D(130)})
    assert "quantity_overrun_partial" in {x["code"] for x in a["alerts"]}
    b=run(totals={"i":D(130)},catalogs={"p":catalog_fingerprint([ITEM])},sets={"x":{"complete":True,"line_count":1}})
    assert "quantity_overrun_known" in {x["code"] for x in b["alerts"]}
    assert "quantity_review_incomplete" not in {x["code"] for x in b["alerts"]}


def test_cancelled_and_draft_not_financially_counted():
    r=run(claims=[{**CLAIM,"status":"draft"},{**CLAIM,"id":"cancel","status":"cancelled"}])
    assert r["claim_count"]==1 and D(r["claim_metrics"]["groups"][0]["claim_value"])==0
    assert "claim_overrun" not in {x["code"] for x in r["alerts"]}
    assert run(contracts=[{**CONTRACT,"status":"cancelled"}])["claim_count"]==0


def test_unknown_tax_and_stale_allowance():
    r=run(claims=[{**CLAIM,"net_value":None}],allowances={"x":{"claim_fingerprint":"old","scope_assessment":"inside"}})
    assert r["claim_metrics"]["excluded_orders"]==1 and not r["claim_metrics"]["groups"]
    assert {"claim_incomparable","allowance_review_stale"} <= {x["code"] for x in r["alerts"]}


def test_empty_is_empty_not_forecast():
    r=run(contracts=[],orders=[],claims=[],items=[])
    assert r["alert_count"]==0 and r["claim_count"]==0 and not r["forecast_available"]


def test_cancelled_parent_conflict_visible():
    r=run(contracts=[{**CONTRACT,"status":"cancelled"}])
    assert any(a["code"]=="cancelled_parent_conflict" and a["severity"]=="high" for a in r["alerts"])

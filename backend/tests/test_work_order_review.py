from datetime import date
from decimal import Decimal
from uuid import uuid4
from app.modules.contracts.work_order_domain import WorkOrderInput,number_key
from app.modules.contracts.work_order_insights import review_order

CID,SID=str(uuid4()),str(uuid4())


def contract(**kw):
    return dict(scope_id=SID,status="active",currency="EGP",amount_basis="before_tax",contract_value=Decimal("1000"),start_date=None,end_date=date(2027,1,1)) | kw


def order(**kw):
    return WorkOrderInput(**(dict(contract_id=CID,number="PO-٠٠١",title="Test",current_value="300") | kw))


def test_number_normalization():
    assert number_key(" PO-٠٠١ ")==number_key("po-001")
    assert number_key("001")!=number_key("1")


def test_review_excludes_drafts_and_flags_overrun():
    rows=[dict(status="issued",current_value=Decimal("800"),currency="EGP",amount_basis="before_tax"),dict(status="draft",current_value=Decimal("900"),currency="EGP",amount_basis="before_tax")]
    result=review_order(contract(),rows,order(),{SID},True)
    assert result["committed_value"]=="800"
    assert result["remaining_after"]=="-100"
    assert result["projected_percent"]=="110.00"
    assert "contract_overrun" in {a["code"] for a in result["alerts"]}


def test_unknown_basis_never_calculates_balance():
    result=review_order(contract(amount_basis="unknown"),[],order(),{SID},True)
    assert result["remaining_after"] is None
    assert result["projected_percent"] is None


def test_scope_and_dates_require_review_not_surcharge():
    result=review_order(contract(),[],order(scope_id=str(uuid4()),end_date=date(2028,1,1)),{SID},False)
    assert {"scope_not_explicit","after_contract_end"} <= {a["code"] for a in result["alerts"]}
    assert "surcharge" not in result

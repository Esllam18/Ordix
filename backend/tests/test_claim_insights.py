from datetime import date
from decimal import Decimal
from uuid import uuid4
import pytest
from pydantic import ValidationError
from app.modules.contracts.claim_domain import ClaimInput
from app.modules.contracts.claim_insights import claim_balance,review_claim

TODAY=date(2026,12,10)
OID=str(uuid4())


def po(**kw):
    return dict(status="issued",current_value=Decimal("1000"),currency="EGP",amount_basis="before_tax",start_date=None,end_date=None) | kw


def body(**kw):
    return ClaimInput(**(dict(work_order_id=OID,number="001",claim_date=TODAY,net_value="100",tax_value="14",gross_value="114") | kw))


def test_tax_split_is_exact():
    with pytest.raises(ValidationError):
        body(gross_value="115")
    with pytest.raises(ValidationError):
        body(net_value=None)
    assert body(net_value=None,tax_value=None).gross_value==Decimal("114")


def test_drafts_excluded_and_overrun_on_same_basis():
    rows=[dict(status="issued",currency="EGP",net_value=Decimal("950"),gross_value=Decimal("1083")),
          dict(status="draft",currency="EGP",net_value=Decimal("500"),gross_value=Decimal("570"))]
    result=review_claim(po(),rows,body(),TODAY)
    assert result["before"]["effective_value"]=="950"
    assert result["after"]["remaining_value"]=="-50"
    assert result["after"]["overrun"] is True


def test_gross_basis_and_missing_net():
    b=body(net_value=None,tax_value=None)
    assert review_claim(po(),[],b,TODAY)["after"]["remaining_value"] is None
    assert review_claim(po(amount_basis="including_tax"),[],b,TODAY)["after"]["remaining_value"]=="886"


def test_period_not_billing_date():
    result=review_claim(po(end_date=date(2026,11,30)),[],body(period_end=date(2026,11,29)),TODAY)
    assert "period_after_po" not in {a["code"] for a in result["alerts"]}


def test_approved_counted_once_and_unknown_basis():
    row=dict(status="approved",currency="EGP",net_value=Decimal("10"),gross_value=Decimal("11"))
    assert claim_balance(po(),[row])["remaining_value"]=="990"
    assert claim_balance(po(amount_basis="unknown"),[row])["remaining_value"] is None


def test_execution_draft_without_final_number_date_or_value():
    b=ClaimInput(work_order_id=OID)
    result=review_claim(po(),[],b,TODAY)
    assert result["before"]["remaining_value"]=="1000"
    assert result["after"]["remaining_value"] is None
    assert "claim_identity_incomplete" in {a["code"] for a in result["alerts"]}
    with pytest.raises(ValidationError):
        ClaimInput(work_order_id=OID,status="issued")

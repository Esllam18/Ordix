from datetime import date
from decimal import Decimal
from app.modules.contracts.portfolio import portfolio_summary


def row(id,**kw):
    return dict(id=id,contract_number=id,name=id,status="active",currency="EGP",amount_basis="before_tax",
        contract_value=Decimal("100.125"),original_value=Decimal("100.125"),opening_difference=Decimal(0),
        end_date=date(2027,1,1),document_id="doc",boq_document_id="boq",**{}) | kw


def test_portfolio_separates_basis_currency_and_status():
    rows=[row("a"),row("b",currency="USD"),row("c",amount_basis="including_tax"),
        row("d",amount_basis="unknown"),row("e",status="cancelled")]
    result=portfolio_summary(rows,date(2026,12,10))
    assert result["contract_count"]==5 and result["included_count"]==3
    assert len(result["groups"])==3
    assert all(g["current_value"]=="100.125" for g in result["groups"])
    assert result["po_metrics"] is None and result["claim_metrics"] is None


def test_high_risk_and_missing_data():
    result=portfolio_summary([row("a",end_date=date(2026,12,9)),row("b",original_value=None,boq_document_id=None)],date(2026,12,10))
    assert result["alerts"][0]["code"]=="past_end"
    assert result["alerts"][0]["evidence"]["days"]==-1
    assert {a["code"] for a in result["alerts"]}=={"past_end","original_unknown","boq_missing","end_soon"}


def test_empty_is_empty_not_fake_totals():
    result=portfolio_summary([],date(2026,12,10))
    assert result["groups"]==[] and result["alerts"]==[]

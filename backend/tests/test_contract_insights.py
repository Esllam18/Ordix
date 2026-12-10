from datetime import date
from decimal import Decimal
from app.modules.contracts.insights import contract_insights


def test_missing_is_not_zero():
    result = contract_insights({"contract_value":Decimal("100"),"amount_basis":"unknown"}, [], date(2026,12,10))
    assert result["original_value"] is None
    assert result["opening_difference"] is None
    assert result["po_metrics"] is None
    assert {a["code"] for a in result["alerts"]} == {"original_unknown","basis_unknown","contract_document_missing","boq_missing"}


def test_adjustments_and_deadline():
    result = contract_insights({"contract_value":Decimal("120"),"original_value":Decimal("100"),"amount_basis":"before_tax",
        "status":"active","end_date":date(2026,12,20),"document_id":"x","boq_document_id":"y"},
        [{"direction":"increase","amount":Decimal("30")},{"direction":"decrease","amount":Decimal("10")}],date(2026,12,10))
    assert result["recorded_increases"] == "30"
    assert result["recorded_decreases"] == "10"
    assert result["opening_difference"] == "0"
    assert result["days_to_end"] == 10
    assert [a["code"] for a in result["alerts"]] == ["end_soon"]


def test_unreconciled_opening_difference():
    result=contract_insights({"contract_value":Decimal("110"),"original_value":Decimal("100")},[],date(2026,12,10))
    assert result["opening_difference"]=="10"
    assert any(a["code"]=="opening_difference" for a in result["alerts"])

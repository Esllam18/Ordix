from decimal import Decimal
from uuid import uuid4
import pytest
from pydantic import ValidationError
from app.modules.contracts.domain import ContractInput, ScopeInput


def contract(**values):
    return ContractInput(**{"scope_id": str(uuid4()), "contract_number": "00042/2026",
                          "contract_value": "1200000.1250", **values})


def test_preserves_number_and_exact_money():
    result = contract()
    assert result.contract_number == "00042/2026"
    assert result.contract_value == Decimal("1200000.1250")
    assert result.currency == "EGP"


@pytest.mark.parametrize("values", [{"contract_value": "-1"}, {"contract_value": "0.00001"},
    {"contract_value": "NaN"}, {"contract_number": " "},
    {"start_date": "2026-12-10", "end_date": "2026-12-09"}, {"currency": "egp"}])
def test_invalid_contract(values):
    with pytest.raises(ValidationError):
        contract(**values)


def test_custom_scope():
    assert ScopeInput(name_ar="  نطاق أعمال مدنية  ").name_ar == "نطاق أعمال مدنية"

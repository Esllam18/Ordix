from datetime import date
from decimal import Decimal
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, ConfigDict, model_validator

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
Money = Annotated[Decimal, Field(ge=0, max_digits=20, decimal_places=4, allow_inf_nan=False)]


class ScopeInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name_ar: Name
    name_en: Name | None = None


class ContractInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    scope_id: UUID
    contract_number: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160)]
    name: Annotated[str, StringConstraints(strip_whitespace=True, max_length=240)] | None = None
    contract_value: Money
    currency: Annotated[str, StringConstraints(pattern=r"^[A-Z]{3}$")] = "EGP"
    start_date: date | None = None
    end_date: date | None = None
    document_id: UUID | None = None

    @model_validator(mode="after")
    def valid_dates(self):
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("End date precedes start date")
        return self

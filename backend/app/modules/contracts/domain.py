from datetime import date
from decimal import Decimal
from typing import Annotated, Literal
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
    client_name: Name | None = None
    sector: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)] | None = None
    project_type: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)] | None = None
    original_value: Money | None = None
    amount_basis: Literal["unknown", "before_tax", "including_tax"] = "unknown"
    status: Literal["unknown", "draft", "active", "suspended", "completed", "cancelled"] = "unknown"
    description: Annotated[str, StringConstraints(strip_whitespace=True, max_length=4000)] | None = None
    acceptance_date: date | None = None
    duration: Annotated[int, Field(ge=1, le=36500)] | None = None
    duration_unit: Literal["days", "months", "years"] | None = None
    boq_document_id: UUID | None = None
    additional_scope_ids: Annotated[list[UUID], Field(max_length=100)] = Field(default_factory=list)
    end_convention: Literal['unknown','anniversary','inclusive'] = 'unknown'

    @model_validator(mode="after")
    def valid_dates(self):
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("End date precedes start date")
        if (self.duration is None) != (self.duration_unit is None):
            raise ValueError("Duration and unit must be specified together")
        if self.scope_id in self.additional_scope_ids or len(set(self.additional_scope_ids)) != len(self.additional_scope_ids):
            raise ValueError("Duplicate coverage scope")
        return self


class AdjustmentInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    direction: Literal["increase", "decrease"]
    amount: Annotated[Decimal, Field(gt=0, max_digits=20, decimal_places=4, allow_inf_nan=False)]
    effective_date: date
    reference: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160)]
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000)]
    document_id: UUID


class MetadataInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: Annotated[int, Field(ge=0)]
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2000)]
    name: Annotated[str, StringConstraints(strip_whitespace=True, max_length=240)] | None = None
    client_name: Name | None = None
    sector: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)] | None = None
    project_type: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)] | None = None
    status: Literal["unknown","draft","active","suspended","completed","cancelled"]
    description: Annotated[str, StringConstraints(strip_whitespace=True, max_length=4000)] | None = None
    acceptance_date: date | None = None
    start_date: date | None = None
    end_date: date | None = None
    duration: Annotated[int, Field(ge=1, le=36500)] | None = None
    duration_unit: Literal["days","months","years"] | None = None
    end_convention: Literal["unknown","anniversary","inclusive"] = "unknown"
    additional_scope_ids: Annotated[list[UUID], Field(max_length=100)] = Field(default_factory=list)

    @model_validator(mode="after")
    def validate_fields(self):
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("End date precedes start date")
        if (self.duration is None) != (self.duration_unit is None):
            raise ValueError("Duration and unit must be specified together")
        if len(set(self.additional_scope_ids)) != len(self.additional_scope_ids):
            raise ValueError("Duplicate coverage scope")
        return self

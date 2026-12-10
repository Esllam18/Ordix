from datetime import date
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from .domain import Money
from .work_order_domain import Notes, ReviewToken

Kind=Literal["outside_scope","inflation"]
Percent=Annotated[Decimal,Field(ge=0,le=10000,max_digits=12,decimal_places=6,allow_inf_nan=False)]
SignedMoney=Annotated[Decimal,Field(max_digits=20,decimal_places=4,allow_inf_nan=False)]


class AllowanceRule(BaseModel):
    model_config=ConfigDict(extra="forbid")
    kind: Kind
    percent: Percent
    effective_from: date
    effective_to: date | None=None
    reference: Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=160)]
    basis_description: Notes
    document_id: UUID

    @model_validator(mode="after")
    def dates(self):
        if self.effective_to and self.effective_to<self.effective_from:
            raise ValueError("Invalid effective period")
        return self


class AllowanceEntry(BaseModel):
    model_config=ConfigDict(extra="forbid")
    rule_id: UUID
    eligible_base: Money
    effective_date: date
    basis_evidence: Notes


class AllowanceReview(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    base_work: Money
    other_adjustments: SignedMoney=Decimal(0)
    other_adjustments_reason: Notes | None=None
    entries: Annotated[list[AllowanceEntry],Field(max_length=2)]
    document_id: UUID
    reason: Notes
    review_token: ReviewToken | None=None

    @model_validator(mode="after")
    def check_fields(self):
        if len({x.rule_id for x in self.entries})!=len(self.entries):
            raise ValueError("Duplicate rule")
        if self.other_adjustments!=0 and not self.other_adjustments_reason:
            raise ValueError("Explain other adjustments")
        return self

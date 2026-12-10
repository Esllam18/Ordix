from datetime import date
from typing import Annotated, Literal
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from .domain import Money
from .work_order_domain import Notes, ReviewToken


class ClaimInput(BaseModel):
    model_config=ConfigDict(extra="forbid")
    work_order_id: UUID
    number: Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=160)] | None = None
    claim_type: Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=120)] | None = None
    claim_date: date | None = None
    period_start: date | None = None
    period_end: date | None = None
    net_value: Money | None = None
    tax_value: Money | None = None
    gross_value: Money | None = None
    status: Literal["draft","issued"] = "draft"
    document_id: UUID | None = None
    notes: Notes | None = None
    review_reason: Notes | None = None
    review_token: ReviewToken | None = None

    @model_validator(mode="after")
    def validate_fields(self):
        if self.status=="issued" and (self.number is None or self.claim_date is None or self.gross_value is None):
            raise ValueError("Issued claim needs number, date and gross value")
        if (self.net_value is None) != (self.tax_value is None):
            raise ValueError("Net and tax must be supplied together")
        if self.net_value is not None and (self.gross_value is None or self.net_value+self.tax_value!=self.gross_value):
            raise ValueError("Net plus tax must equal gross")
        if self.period_start and self.period_end and self.period_start>self.period_end:
            raise ValueError("Invalid claim period")
        return self



class ClaimDraftUpdate(ClaimInput):
    expected_revision: Annotated[int,Field(ge=0)]
    reason: Notes


class ClaimTrackingInput(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    priority: Literal["normal","important","urgent"]
    assignee_id: UUID | None = None
    next_follow_up: date | None = None
    last_contact: date | None = None
    required_action: Notes | None = None
    blocker: Notes | None = None
    reason: Notes


class ClaimWorkflowAction(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    action: Literal["initialize","advance","return","request_completion","finish"]
    stage_id: Annotated[str,StringConstraints(min_length=1,max_length=64)] | None = None
    reason: Notes
    evidence_document_id: UUID | None = None

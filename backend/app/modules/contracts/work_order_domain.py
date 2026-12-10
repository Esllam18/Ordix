from datetime import date
from typing import Annotated, Literal
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from .domain import Money

Short = Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=120)]
Title = Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=240)]
Notes = Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=4000)]


def number_key(value: str) -> str:
    return value.strip().translate(str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹","01234567890123456789")).lower()


class WorkOrderInput(BaseModel):
    model_config=ConfigDict(extra="forbid")
    contract_id: UUID
    number: Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=160)]
    title: Title
    scope_id: UUID | None = None
    area_id: UUID | None = None
    governorate: Short | None = None
    project: Title | None = None
    site: Title | None = None
    project_type: Short | None = None
    original_value: Money | None = None
    current_value: Money
    status: Literal["draft","issued"] = "draft"
    issue_date: date | None = None
    start_date: date | None = None
    end_date: date | None = None
    duration: Annotated[int,Field(ge=1,le=36500)] | None = None
    duration_unit: Literal["days","months","years"] | None = None
    end_convention: Literal["unknown","anniversary","inclusive"] = "unknown"
    scope_assessment: Literal["undetermined","inside","outside"] = "undetermined"
    scope_evidence: Notes | None = None
    document_id: UUID | None = None
    boq_document_id: UUID | None = None
    notes: Notes | None = None
    review_reason: Notes | None = None

    @model_validator(mode="after")
    def validate_fields(self):
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("End before start")
        if (self.duration is None) != (self.duration_unit is None):
            raise ValueError("Duration and unit must be specified together")
        if self.scope_assessment != "undetermined" and not self.scope_evidence:
            raise ValueError("Scope decision requires evidence")
        if self.status == "issued" and not self.issue_date:
            raise ValueError("Issued work order requires issue date")
        return self


from .domain import AdjustmentInput


class WorkOrderAdjustment(AdjustmentInput):
    expected_revision: Annotated[int,Field(ge=0)]
    review_token: Annotated[str,StringConstraints(pattern=r'^[a-f0-9]{64}


class WorkOrderTransition(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    review_token: Annotated[str,StringConstraints(pattern=r"^[a-f0-9]{64}$")] | None = None
    target: Literal["issued","completed","cancelled"]
    effective_date: date
    reason: Notes
    document_id: UUID | None = None
)] | None = None


class WorkOrderTransition(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    target: Literal["issued","completed","cancelled"]
    effective_date: date
    reason: Notes
    document_id: UUID | None = None

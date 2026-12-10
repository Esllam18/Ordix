from decimal import Decimal
from typing import Annotated,Literal
from uuid import UUID
from pydantic import BaseModel,ConfigDict,Field,StringConstraints,model_validator
from .work_order_domain import Notes,ReviewToken

Qty=Annotated[Decimal,Field(ge=0,max_digits=24,decimal_places=8,allow_inf_nan=False)]
Percent=Annotated[Decimal,Field(ge=0,le=10000,max_digits=12,decimal_places=6,allow_inf_nan=False)]
Column=Annotated[str,StringConstraints(pattern=r"^[A-Z]{1,3}$")]
Code=Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=160)]
Unit=Annotated[str,StringConstraints(strip_whitespace=True,min_length=1,max_length=120)]


class Columns(BaseModel):
    model_config=ConfigDict(extra="forbid")
    code: Column="A"
    description: Column="B"
    unit: Column="C"
    quantity: Column="D"
    rate: Column="E"
    total: Column="F"

    @model_validator(mode="after")
    def distinct(self):
        if len(set(self.model_dump().values()))!=6:
            raise ValueError("Distinct columns required")
        return self


class ReviewedItem(BaseModel):
    model_config=ConfigDict(extra="forbid")
    row: Annotated[int,Field(ge=1,le=100000)]
    code: Code
    description: Notes
    unit: Unit
    quantity: Qty | None=None
    rate: Qty | None=None
    rate_basis: Literal["unknown","before_tax","including_tax"]="unknown"
    contract_item_id: UUID | None=None
    tolerance_percent: Percent | None=None
    tolerance_document_id: UUID | None=None
    reason: Notes

    @model_validator(mode="after")
    def tolerance_pair(self):
        if (self.tolerance_percent is None)!=(self.tolerance_document_id is None):
            raise ValueError("Explicit tolerance needs evidence")
        return self


class BoqApproval(BaseModel):
    model_config=ConfigDict(extra="forbid")
    source_document_id: UUID
    source_version: Annotated[int,Field(ge=1)]
    source_sha256: ReviewToken
    sheet: Annotated[str,StringConstraints(min_length=1,max_length=128)]
    columns: Columns=Field(default_factory=Columns)
    items: Annotated[list[ReviewedItem],Field(min_length=1,max_length=100)]

    @model_validator(mode="after")
    def batch_range(self):
        rows=[x.row for x in self.items]
        if len(set(rows))!=len(rows) or max(rows)-min(rows)>=200:
            raise ValueError("Review one range of at most 200 distinct rows")
        return self


class QuantityLine(BaseModel):
    model_config=ConfigDict(extra="forbid")
    po_item_id: UUID
    quantity: Qty


class QuantityReview(BaseModel):
    model_config=ConfigDict(extra="forbid")
    expected_revision: Annotated[int,Field(ge=0)]
    lines: Annotated[list[QuantityLine],Field(max_length=2000)]
    complete: bool=False
    evidence_document_id: UUID
    reason: Notes
    review_token: ReviewToken | None=None

    @model_validator(mode="after")
    def unique_items(self):
        if len({x.po_item_id for x in self.lines})!=len(self.lines):
            raise ValueError("Duplicate item")
        return self


class CatalogReview(BaseModel):
    model_config=ConfigDict(extra="forbid")
    fingerprint: ReviewToken
    document_id: UUID
    reason: Notes

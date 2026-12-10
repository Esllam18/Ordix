"""Tenant-scoped work orders; normalized number unique within parent contract."""
from alembic import op
import sqlalchemy as sa

revision = "0017_work_orders"
down_revision = "0016_large_xlsx"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("work_orders",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("id",sa.String(36),primary_key=True),
        sa.Column("contract_id",sa.String(36),nullable=False),
        sa.Column("number",sa.String(160),nullable=False),
        sa.Column("number_key",sa.String(160),nullable=False),
        sa.Column("title",sa.String(240),nullable=False),
        sa.Column("scope_id",sa.String(36),nullable=False),
        sa.Column("area_id",sa.String(36)),
        sa.Column("governorate",sa.String(120)),
        sa.Column("project",sa.String(240)),
        sa.Column("site",sa.String(240)),
        sa.Column("project_type",sa.String(120)),
        sa.Column("original_value",sa.Numeric(20,4)),
        sa.Column("current_value",sa.Numeric(20,4),nullable=False),
        sa.Column("currency",sa.String(3),nullable=False),
        sa.Column("amount_basis",sa.String(20),nullable=False),
        sa.Column("status",sa.String(20),nullable=False),
        sa.Column("issue_date",sa.Date()),
        sa.Column("start_date",sa.Date()),
        sa.Column("end_date",sa.Date()),
        sa.Column("duration",sa.Integer()),
        sa.Column("duration_unit",sa.String(10)),
        sa.Column("end_convention",sa.String(20),nullable=False),
        sa.Column("scope_assessment",sa.String(20),nullable=False),
        sa.Column("scope_evidence",sa.Text()),
        sa.Column("review_reason",sa.Text()),
        sa.Column("review_snapshot",sa.JSON(),nullable=False),
        sa.Column("document_id",sa.String(36)),
        sa.Column("document_version",sa.Integer()),
        sa.Column("boq_document_id",sa.String(36)),
        sa.Column("boq_document_version",sa.Integer()),
        sa.Column("notes",sa.Text()),
        sa.Column("created_by",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","contract_id"],["contracts.organization_id","contracts.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","scope_id"],["organization_scopes.organization_id","organization_scopes.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","area_id"],["organization_scopes.organization_id","organization_scopes.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","boq_document_id","boq_document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.UniqueConstraint("organization_id","contract_id","number_key",name="uq_po_contract_number"),
        sa.CheckConstraint("current_value >= 0 AND (original_value IS NULL OR original_value >= 0)",name="ck_po_value"),
        sa.CheckConstraint("status IN ('draft','issued','completed','cancelled')",name="ck_po_status"),
        sa.CheckConstraint("scope_assessment IN ('undetermined','inside','outside')",name="ck_po_scope_assessment"),
        sa.CheckConstraint("scope_assessment='undetermined' OR (scope_evidence IS NOT NULL AND length(trim(scope_evidence))>0)",name="ck_po_scope_evidence"),
        sa.CheckConstraint("amount_basis IN ('unknown','before_tax','including_tax')",name="ck_po_basis"),
        sa.CheckConstraint("start_date IS NULL OR end_date IS NULL OR end_date >= start_date",name="ck_po_dates"),
        sa.CheckConstraint("(duration IS NULL AND duration_unit IS NULL) OR (duration IS NOT NULL AND duration > 0 AND duration_unit IS NOT NULL AND duration_unit IN ('days','months','years'))",name="ck_po_duration"),
        sa.CheckConstraint("end_convention IN ('unknown','anniversary','inclusive')",name="ck_po_end_convention"),
        sa.CheckConstraint("(document_id IS NULL)=(document_version IS NULL) AND (boq_document_id IS NULL)=(boq_document_version IS NULL)",name="ck_po_document_pairs"),
    )
    op.create_index("ix_po_org_contract_time","work_orders",["organization_id","contract_id","created_at"])


def downgrade():
    raise RuntimeError("Restore a verified backup; work orders must not be discarded.")

"""Single operational claim / internal invoice, unique within work order."""
from alembic import op
import sqlalchemy as sa

revision = "0019_claims"
down_revision = "0018_po_history"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("claims",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("id",sa.String(36),primary_key=True),
        sa.Column("work_order_id",sa.String(36),nullable=False),
        sa.Column("number",sa.String(160),nullable=False),
        sa.Column("number_key",sa.String(160),nullable=False),
        sa.Column("claim_date",sa.Date(),nullable=False),
        sa.Column("period_start",sa.Date()),
        sa.Column("period_end",sa.Date()),
        sa.Column("net_value",sa.Numeric(20,4)),
        sa.Column("tax_value",sa.Numeric(20,4)),
        sa.Column("gross_value",sa.Numeric(20,4),nullable=False),
        sa.Column("currency",sa.String(3),nullable=False),
        sa.Column("status",sa.String(20),nullable=False),
        sa.Column("document_id",sa.String(36)),
        sa.Column("document_version",sa.Integer()),
        sa.Column("notes",sa.Text()),
        sa.Column("review_reason",sa.Text()),
        sa.Column("review_snapshot",sa.JSON(),nullable=False),
        sa.Column("created_by",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","work_order_id"],["work_orders.organization_id","work_orders.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.UniqueConstraint("organization_id","work_order_id","number_key",name="uq_claim_po_number"),
        sa.CheckConstraint("status IN ('draft','issued','approved','cancelled')",name="ck_claim_status"),
        sa.CheckConstraint("gross_value >= 0 AND (net_value IS NULL OR net_value >= 0) AND (tax_value IS NULL OR tax_value >= 0)",name="ck_claim_values"),
        sa.CheckConstraint("(net_value IS NULL AND tax_value IS NULL) OR (net_value IS NOT NULL AND tax_value IS NOT NULL AND net_value+tax_value=gross_value)",name="ck_claim_tax_split"),
        sa.CheckConstraint("(document_id IS NULL)=(document_version IS NULL)",name="ck_claim_doc"),
        sa.CheckConstraint("period_start IS NULL OR period_end IS NULL OR period_start<=period_end",name="ck_claim_period"))
    op.create_index("ix_claim_po_date","claims",["organization_id","work_order_id","claim_date"])


def downgrade():
    raise RuntimeError("Restore a verified backup; claims must not be discarded.")

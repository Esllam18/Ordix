"""Reviewed BOQ identities and immutable claim quantity review sets."""
from alembic import op
import sqlalchemy as sa

revision = "0022_boq_quantity_ledger"
down_revision = "0021_claim_tracking"
branch_labels = None
depends_on = None


def common():
    return [
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("id",sa.String(36),primary_key=True),
        sa.Column("code",sa.String(160),nullable=False),
        sa.Column("code_key",sa.String(160),nullable=False),
        sa.Column("description",sa.Text(),nullable=False),
        sa.Column("unit",sa.String(120),nullable=False),
        sa.Column("quantity",sa.Numeric(24,8)),
        sa.Column("rate",sa.Numeric(24,8)),
        sa.Column("rate_basis",sa.String(20),nullable=False),
        sa.Column("source_document_id",sa.String(36),nullable=False),
        sa.Column("source_version",sa.Integer(),nullable=False),
        sa.Column("source_sheet",sa.String(128),nullable=False),
        sa.Column("source_row",sa.Integer(),nullable=False),
        sa.Column("source_snapshot",sa.JSON(),nullable=False),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","source_document_id","source_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("(quantity IS NULL OR quantity>=0) AND (rate IS NULL OR rate>=0)"),
        sa.CheckConstraint("rate_basis IN ('unknown','before_tax','including_tax')"),
        sa.CheckConstraint("source_row BETWEEN 1 AND 100000"),
    ]


def upgrade():
    op.create_table("contract_boq_items",*common(),
        sa.Column("contract_id",sa.String(36),nullable=False),
        sa.ForeignKeyConstraint(["organization_id","contract_id"],["contracts.organization_id","contracts.id"],ondelete="RESTRICT"),
        sa.UniqueConstraint("organization_id","contract_id","code_key",name="uq_contract_boq_code"),
        sa.UniqueConstraint("organization_id","contract_id","source_document_id","source_version","source_sheet","source_row",name="uq_contract_boq_source"),
        sa.UniqueConstraint("organization_id","contract_id","id",name="uq_contract_boq_identity"))
    op.create_unique_constraint("uq_po_contract_identity","work_orders",["organization_id","contract_id","id"])
    op.create_table("po_boq_items",*common(),
        sa.Column("contract_id",sa.String(36),nullable=False),
        sa.Column("work_order_id",sa.String(36),nullable=False),
        sa.Column("contract_item_id",sa.String(36),nullable=False),
        sa.Column("tolerance_percent",sa.Numeric(12,6)),
        sa.Column("tolerance_document_id",sa.String(36)),
        sa.Column("tolerance_document_version",sa.Integer()),
        sa.ForeignKeyConstraint(["organization_id","contract_id","work_order_id"],["work_orders.organization_id","work_orders.contract_id","work_orders.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","contract_id","contract_item_id"],["contract_boq_items.organization_id","contract_boq_items.contract_id","contract_boq_items.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","tolerance_document_id","tolerance_document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("(tolerance_percent IS NULL AND tolerance_document_id IS NULL AND tolerance_document_version IS NULL) OR (tolerance_percent BETWEEN 0 AND 10000 AND tolerance_percent IS NOT NULL AND tolerance_document_id IS NOT NULL AND tolerance_document_version IS NOT NULL)",name="ck_po_boq_tolerance"),
        sa.UniqueConstraint("organization_id","work_order_id","code_key",name="uq_po_boq_code"),
        sa.UniqueConstraint("organization_id","work_order_id","source_document_id","source_version","source_sheet","source_row",name="uq_po_boq_source"),
        sa.UniqueConstraint("organization_id","work_order_id","contract_item_id",name="uq_po_boq_parent_item"),
        sa.UniqueConstraint("organization_id","work_order_id","id",name="uq_po_boq_identity"))
    op.create_unique_constraint("uq_claim_po_identity","claims",["organization_id","work_order_id","id"])
    op.create_table("claim_quantity_sets",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("claim_id",sa.String(36),primary_key=True),
        sa.Column("revision",sa.Integer(),primary_key=True),
        sa.Column("work_order_id",sa.String(36),nullable=False),
        sa.Column("complete",sa.Boolean(),nullable=False),
        sa.Column("evidence_document_id",sa.String(36),nullable=False),
        sa.Column("evidence_version",sa.Integer(),nullable=False),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","work_order_id","claim_id"],["claims.organization_id","claims.work_order_id","claims.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","evidence_document_id","evidence_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.UniqueConstraint("organization_id","work_order_id","claim_id","revision",name="uq_claim_qty_set_identity"))
    op.create_table("claim_quantity_lines",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("claim_id",sa.String(36),primary_key=True),
        sa.Column("revision",sa.Integer(),primary_key=True),
        sa.Column("po_item_id",sa.String(36),primary_key=True),
        sa.Column("work_order_id",sa.String(36),nullable=False),
        sa.Column("quantity",sa.Numeric(24,8),nullable=False),
        sa.ForeignKeyConstraint(["organization_id","work_order_id","claim_id","revision"],["claim_quantity_sets.organization_id","claim_quantity_sets.work_order_id","claim_quantity_sets.claim_id","claim_quantity_sets.revision"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","work_order_id","po_item_id"],["po_boq_items.organization_id","po_boq_items.work_order_id","po_boq_items.id"],ondelete="RESTRICT"),
        sa.CheckConstraint("quantity>=0"))
    op.create_index("ix_qty_line_po_item","claim_quantity_lines",["organization_id","work_order_id","po_item_id"])


def downgrade():
    raise RuntimeError("Restore a verified backup; quantity review history must not be discarded.")

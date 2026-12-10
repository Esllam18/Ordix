"""Audited work-order changes and optimistic concurrency."""
from alembic import op
import sqlalchemy as sa

revision = "0018_po_history"
down_revision = "0017_work_orders"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("work_orders",sa.Column("revision",sa.Integer(),nullable=False,server_default="0"))
    op.create_table("work_order_events",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("work_order_id",sa.String(36),primary_key=True),
        sa.Column("revision",sa.Integer(),primary_key=True),
        sa.Column("kind",sa.String(20),nullable=False),
        sa.Column("reference",sa.String(160)),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("effective_date",sa.Date(),nullable=False),
        sa.Column("amount",sa.Numeric(20,4)),
        sa.Column("document_id",sa.String(36)),
        sa.Column("document_version",sa.Integer()),
        sa.Column("before",sa.JSON(),nullable=False),
        sa.Column("after",sa.JSON(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","work_order_id"],["work_orders.organization_id","work_orders.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("kind IN ('increase','decrease','status')",name="ck_po_event_kind"),
        sa.CheckConstraint("(kind='status' AND amount IS NULL) OR (kind IN ('increase','decrease') AND amount IS NOT NULL AND amount>0 AND reference IS NOT NULL AND document_id IS NOT NULL)",name="ck_po_event_amount"),
        sa.CheckConstraint("(document_id IS NULL)=(document_version IS NULL)",name="ck_po_event_doc"))
    op.execute("CREATE UNIQUE INDEX uq_po_event_reference ON work_order_events (organization_id,work_order_id,lower(reference)) WHERE reference IS NOT NULL")


def downgrade():
    raise RuntimeError("Restore a verified backup; work-order history must not be discarded.")

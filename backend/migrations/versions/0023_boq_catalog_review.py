"""Evidence-backed PO catalog attestations; append-only and invalidated by new items."""
from alembic import op
import sqlalchemy as sa

revision = "0023_boq_catalog_review"
down_revision = "0022_boq_quantity_ledger"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("po_boq_catalog_reviews",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("work_order_id",sa.String(36),primary_key=True),
        sa.Column("id",sa.String(36),primary_key=True),
        sa.Column("fingerprint",sa.String(64),nullable=False),
        sa.Column("item_count",sa.Integer(),nullable=False),
        sa.Column("document_id",sa.String(36),nullable=False),
        sa.Column("document_version",sa.Integer(),nullable=False),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","work_order_id"],["work_orders.organization_id","work_orders.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("item_count BETWEEN 1 AND 2000"))
    op.create_index("ix_po_catalog_reviews_latest","po_boq_catalog_reviews",["organization_id","work_order_id","created_at"])


def downgrade():
    raise RuntimeError("Restore a verified backup; review history must not be discarded.")

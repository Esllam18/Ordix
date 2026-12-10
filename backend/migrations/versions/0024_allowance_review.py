"""Documented allowance rules and reconciled claim review snapshots."""
from alembic import op
import sqlalchemy as sa

revision = "0024_allowance_review"
down_revision = "0023_boq_catalog_review"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("allowance_rules",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("id",sa.String(36),primary_key=True),
        sa.Column("contract_id",sa.String(36),nullable=False),
        sa.Column("work_order_id",sa.String(36)),
        sa.Column("kind",sa.String(20),nullable=False),
        sa.Column("percent",sa.Numeric(12,6),nullable=False),
        sa.Column("effective_from",sa.Date(),nullable=False),
        sa.Column("effective_to",sa.Date()),
        sa.Column("reference",sa.String(160),nullable=False),
        sa.Column("basis_description",sa.Text(),nullable=False),
        sa.Column("document_id",sa.String(36),nullable=False),
        sa.Column("document_version",sa.Integer(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","contract_id"],["contracts.organization_id","contracts.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","contract_id","work_order_id"],["work_orders.organization_id","work_orders.contract_id","work_orders.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("kind IN ('outside_scope','inflation')"),
        sa.CheckConstraint("percent BETWEEN 0 AND 10000"),
        sa.CheckConstraint("effective_to IS NULL OR effective_to>=effective_from"))
    op.create_index("ix_allowance_rules_context","allowance_rules",["organization_id","contract_id","work_order_id","kind"])
    op.create_table("claim_allowance_reviews",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("claim_id",sa.String(36),primary_key=True),
        sa.Column("revision",sa.Integer(),primary_key=True),
        sa.Column("claim_fingerprint",sa.String(64),nullable=False),
        sa.Column("base_work",sa.Numeric(20,4),nullable=False),
        sa.Column("other_adjustments",sa.Numeric(20,4),nullable=False),
        sa.Column("document_id",sa.String(36),nullable=False),
        sa.Column("document_version",sa.Integer(),nullable=False),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("snapshot",sa.JSON(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","claim_id"],["claims.organization_id","claims.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("base_work>=0"))


def downgrade():
    raise RuntimeError("Restore a verified backup; allowance review history must not be discarded.")

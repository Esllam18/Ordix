"""Explicit additional coverage and versioned contract metadata."""
from alembic import op
import sqlalchemy as sa

revision = "0014_contract_coverage"
down_revision = "0013_contract_intelligence"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("contracts", sa.Column("metadata_revision", sa.Integer(), nullable=False, server_default="0"))
    op.add_column("contracts", sa.Column("end_convention", sa.String(20), nullable=False, server_default="unknown"))
    op.create_check_constraint("ck_contract_end_convention", "contracts", "end_convention IN ('unknown','anniversary','inclusive')")
    op.create_table("contract_coverage",
        sa.Column("organization_id", sa.String(36), primary_key=True),
        sa.Column("contract_id", sa.String(36), primary_key=True),
        sa.Column("scope_id", sa.String(36), primary_key=True),
        sa.ForeignKeyConstraint(["organization_id","contract_id"], ["contracts.organization_id","contracts.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","scope_id"], ["organization_scopes.organization_id","organization_scopes.id"], ondelete="RESTRICT"))
    op.create_index("ix_coverage_org_scope", "contract_coverage", ["organization_id","scope_id"])
    op.create_table("contract_metadata_history",
        sa.Column("organization_id", sa.String(36), primary_key=True),
        sa.Column("contract_id", sa.String(36), primary_key=True),
        sa.Column("revision", sa.Integer(), primary_key=True),
        sa.Column("actor_id", sa.String(36), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("before", sa.JSON(), nullable=False),
        sa.Column("after", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","contract_id"], ["contracts.organization_id","contracts.id"], ondelete="RESTRICT"))


def downgrade():
    raise RuntimeError("Restore a verified backup; contract coverage and history must not be discarded.")

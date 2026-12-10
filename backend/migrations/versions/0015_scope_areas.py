"""Explicit organization-owned scope/area links; no inferred geographic hierarchy."""
from alembic import op
import sqlalchemy as sa

revision = "0015_scope_areas"
down_revision = "0014_contract_coverage"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("scope_area_links",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("scope_id",sa.String(36),primary_key=True),
        sa.Column("area_id",sa.String(36),primary_key=True),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","scope_id"],["organization_scopes.organization_id","organization_scopes.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","area_id"],["organization_scopes.organization_id","organization_scopes.id"],ondelete="RESTRICT"),
        sa.CheckConstraint("scope_id <> area_id",name="ck_scope_area_distinct"))
    op.create_index("ix_scope_area_reverse","scope_area_links",["organization_id","area_id"])


def downgrade():
    raise RuntimeError("Restore a verified backup; scope links must not be silently discarded.")

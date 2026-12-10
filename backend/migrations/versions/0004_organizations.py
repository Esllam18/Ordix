"""Organization membership boundary."""
from alembic import op
import sqlalchemy as sa

revision = "0004_organizations"
down_revision = "0003_google_identity"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "organizations",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("name", sa.String(160), nullable=False),
        sa.Column("active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_table(
        "organization_memberships",
        sa.Column("organization_id", sa.String(36), sa.ForeignKey("organizations.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("identity_users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("role", sa.String(20), nullable=False),
        sa.Column("active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.CheckConstraint("role IN ('owner', 'member')", name="ck_org_membership_role"),
    )
    op.create_index("ix_org_membership_user", "organization_memberships", ["user_id"])


def downgrade() -> None:
    op.drop_table("organization_memberships")
    op.drop_table("organizations")

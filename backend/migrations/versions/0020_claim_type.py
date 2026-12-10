"""Preserve optional claim type; old records remain unclassified."""
from alembic import op
import sqlalchemy as sa

revision = "0020_claim_type"
down_revision = "0019_claims"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("claims", sa.Column("claim_type",sa.String(120),nullable=True))


def downgrade():
    raise RuntimeError("Restore a verified backup; claim classification must not be discarded.")

"""Associate a verified Google subject with a local identity."""
from alembic import op
import sqlalchemy as sa

revision = "0003_google_identity"
down_revision = "0002_identity"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("identity_users", sa.Column("google_subject", sa.String(255), nullable=True))
    op.create_unique_constraint("uq_identity_google_subject", "identity_users", ["google_subject"])


def downgrade() -> None:
    op.drop_constraint("uq_identity_google_subject", "identity_users", type_="unique")
    op.drop_column("identity_users", "google_subject")

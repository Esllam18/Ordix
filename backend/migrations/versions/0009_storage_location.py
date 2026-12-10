"""Preserve the backend of each immutable version."""
from alembic import op
import sqlalchemy as sa

revision = "0009_storage_location"
down_revision = "0008_document_library"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("document_versions", sa.Column("storage_backend", sa.String(128), nullable=False, server_default="local"))


def downgrade():
    raise RuntimeError("Restore a verified backup; cloud object locations must not be discarded.")

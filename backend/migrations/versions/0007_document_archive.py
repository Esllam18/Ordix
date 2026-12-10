"""Document archive state; existing objects remain intact."""
from alembic import op
import sqlalchemy as sa

revision = "0007_document_archive"
down_revision = "0006_documents"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("documents", sa.Column("archived_at", sa.DateTime(timezone=True), nullable=True))
    op.create_index("ix_documents_org_archive_time", "documents", ["organization_id", "archived_at", "created_at", "id"])


def downgrade():
    op.drop_index("ix_documents_org_archive_time", table_name="documents")
    op.drop_column("documents", "archived_at")

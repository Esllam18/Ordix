"""Private organization document register."""
from alembic import op
import sqlalchemy as sa

revision = "0006_documents"
down_revision = "0005_team_audit"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "documents",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("organization_id", sa.String(36), sa.ForeignKey("organizations.id"), nullable=False),
        sa.Column("uploaded_by", sa.String(36), sa.ForeignKey("identity_users.id"), nullable=False),
        sa.Column("filename", sa.String(180), nullable=False),
        sa.Column("media_type", sa.String(80), nullable=False),
        sa.Column("size_bytes", sa.Integer(), nullable=False),
        sa.Column("sha256", sa.String(64), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("size_bytes > 0 AND size_bytes <= 10485760", name="ck_document_size"),
    )
    op.create_index("ix_documents_org_time", "documents", ["organization_id", "created_at", "id"])


def downgrade():
    op.drop_table("documents")

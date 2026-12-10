"""Nested folders and immutable document versions."""
from alembic import op
import sqlalchemy as sa

revision = "0008_document_library"
down_revision = "0007_document_archive"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table("document_folders",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("organization_id", sa.String(36), sa.ForeignKey("organizations.id"), nullable=False),
        sa.Column("parent_id", sa.String(36)),
        sa.Column("name", sa.String(100), nullable=False),
        sa.UniqueConstraint("organization_id", "id", name="uq_folder_org_id"),
        sa.ForeignKeyConstraint(["organization_id", "parent_id"], ["document_folders.organization_id", "document_folders.id"]),
    )
    op.execute("CREATE UNIQUE INDEX uq_folder_sibling_name ON document_folders (organization_id, coalesce(parent_id, ''), lower(name))")
    op.add_column("documents", sa.Column("folder_id", sa.String(36)))
    op.add_column("documents", sa.Column("current_version", sa.Integer(), nullable=False, server_default="1"))
    op.add_column("documents", sa.Column("current_object_id", sa.String(36)))
    op.create_foreign_key("fk_document_folder_org", "documents", "document_folders",
                          ["organization_id", "folder_id"], ["organization_id", "id"])
    op.create_index("ix_documents_folder", "documents", ["organization_id", "folder_id"])
    op.create_unique_constraint("uq_document_org_id", "documents", ["organization_id", "id"])
    op.create_table("document_versions",
        sa.Column("organization_id", sa.String(36), nullable=False),
        sa.Column("document_id", sa.String(36), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.Column("object_id", sa.String(36), nullable=False, unique=True),
        sa.Column("filename", sa.String(180), nullable=False),
        sa.Column("media_type", sa.String(80), nullable=False),
        sa.Column("size_bytes", sa.Integer(), nullable=False),
        sa.Column("sha256", sa.String(64), nullable=False),
        sa.Column("uploaded_by", sa.String(36), sa.ForeignKey("identity_users.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("document_id", "number"),
        sa.ForeignKeyConstraint(["organization_id", "document_id"], ["documents.organization_id", "documents.id"]),
        sa.CheckConstraint("number BETWEEN 1 AND 100 AND size_bytes BETWEEN 1 AND 10485760"),
    )
    op.execute("INSERT INTO document_versions (organization_id,document_id,number,object_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at) SELECT organization_id,id,1,id,filename,media_type,size_bytes,sha256,uploaded_by,created_at FROM documents")


def downgrade():
    # Downgrading would discard version metadata and folder relationships.
    raise RuntimeError("Document library downgrade is intentionally unsupported; restore a verified backup instead.")

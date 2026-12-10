"""Optional immutable contract attachment and same-scope duplicate guard."""
from alembic import op
import sqlalchemy as sa

revision = "0011_contract_document"
down_revision = "0010_scope_contracts"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("contracts", sa.Column("document_id", sa.String(36)))
    op.add_column("contracts", sa.Column("document_version", sa.Integer()))
    op.create_unique_constraint("uq_version_org_doc_number", "document_versions",
                                ["organization_id", "document_id", "number"])
    op.create_foreign_key("fk_contract_document_version", "contracts", "document_versions",
                          ["organization_id", "document_id", "document_version"],
                          ["organization_id", "document_id", "number"])
    op.create_check_constraint("ck_contract_attachment_pair", "contracts",
                               "(document_id IS NULL) = (document_version IS NULL)")
    op.execute("CREATE UNIQUE INDEX uq_contract_scope_number ON contracts (organization_id, scope_id, lower(contract_number))")


def downgrade():
    raise RuntimeError("Restore a verified backup; contract attachments must not be discarded.")

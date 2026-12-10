"""Contract commercial details and append-only approved adjustments."""
from alembic import op
import sqlalchemy as sa

revision = "0013_contract_intelligence"
down_revision = "0012_scope_reference_extension"
branch_labels = None
depends_on = None


def upgrade():
    for column in [
        sa.Column("client_name", sa.String(200)),
        sa.Column("sector", sa.String(120)),
        sa.Column("project_type", sa.String(120)),
        sa.Column("original_value", sa.Numeric(20, 4)),
        sa.Column("amount_basis", sa.String(20), nullable=False, server_default="unknown"),
        sa.Column("status", sa.String(20), nullable=False, server_default="unknown"),
        sa.Column("description", sa.Text()),
        sa.Column("acceptance_date", sa.Date()),
        sa.Column("duration", sa.Integer()),
        sa.Column("duration_unit", sa.String(10)),
        sa.Column("boq_document_id", sa.String(36)),
        sa.Column("boq_document_version", sa.Integer()),
    ]:
        op.add_column("contracts", column)
    op.create_foreign_key("fk_contract_boq_version", "contracts", "document_versions",
        ["organization_id", "boq_document_id", "boq_document_version"],
        ["organization_id", "document_id", "number"])
    op.create_check_constraint("ck_contract_boq_pair", "contracts",
        "(boq_document_id IS NULL) = (boq_document_version IS NULL)")
    op.create_check_constraint("ck_contract_original_value", "contracts", "original_value IS NULL OR original_value >= 0")
    op.create_check_constraint("ck_contract_duration", "contracts",
        "(duration IS NULL AND duration_unit IS NULL) OR (duration IS NOT NULL AND duration > 0 AND duration_unit IS NOT NULL AND duration_unit IN ('days','months','years'))")
    op.create_check_constraint("ck_contract_amount_basis", "contracts", "amount_basis IN ('unknown','before_tax','including_tax')")
    op.create_check_constraint("ck_contract_status", "contracts", "status IN ('unknown','draft','active','suspended','completed','cancelled')")
    op.create_table("contract_adjustments",
        sa.Column("organization_id", sa.String(36), primary_key=True),
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("contract_id", sa.String(36), nullable=False),
        sa.Column("direction", sa.String(10), nullable=False),
        sa.Column("amount", sa.Numeric(20, 4), nullable=False),
        sa.Column("effective_date", sa.Date(), nullable=False),
        sa.Column("reference", sa.String(160), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("document_id", sa.String(36), nullable=False),
        sa.Column("document_version", sa.Integer(), nullable=False),
        sa.Column("actor_id", sa.String(36), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","contract_id"], ["contracts.organization_id","contracts.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"], ["document_versions.organization_id","document_versions.document_id","document_versions.number"], ondelete="RESTRICT"),
        sa.CheckConstraint("direction IN ('increase','decrease') AND amount > 0", name="ck_contract_adjustment"),
    )
    op.execute("CREATE UNIQUE INDEX uq_contract_adjustment_ref ON contract_adjustments (organization_id,contract_id,lower(reference))")


def downgrade():
    raise RuntimeError("Restore a verified backup; do not discard contract history.")

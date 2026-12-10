"""Claim tracking independent of financial inclusion."""
from alembic import op
import sqlalchemy as sa

revision = "0021_claim_tracking"
down_revision = "0020_claim_type"
branch_labels = None
depends_on = None


def upgrade():
    for name in ("number","number_key","claim_date","gross_value"):
        op.alter_column("claims",name,nullable=True)
    op.create_check_constraint("ck_claim_effective_identity","claims",
        "status NOT IN ('issued','approved') OR (number IS NOT NULL AND number_key IS NOT NULL AND claim_date IS NOT NULL AND gross_value IS NOT NULL)")
    op.create_check_constraint("ck_claim_number_pair","claims","(number IS NULL)=(number_key IS NULL)")
    op.create_check_constraint("ck_claim_gross_known","claims","net_value IS NULL OR gross_value IS NOT NULL")
    for col in [
        sa.Column("revision",sa.Integer(),nullable=False,server_default="0"),
        sa.Column("workflow_version",sa.String(64)),
        sa.Column("stage_id",sa.String(64)),
        sa.Column("stage_entered_at",sa.DateTime(timezone=True)),
        sa.Column("workflow_completed_at",sa.DateTime(timezone=True)),
        sa.Column("assignee_id",sa.String(36)),
        sa.Column("priority",sa.String(12),nullable=False,server_default="normal"),
        sa.Column("next_follow_up",sa.Date()),
        sa.Column("last_contact",sa.Date()),
        sa.Column("required_action",sa.Text()),
        sa.Column("blocker",sa.Text()),
    ]:
        op.add_column("claims",col)
    op.create_check_constraint("ck_claim_priority","claims","priority IN ('normal','important','urgent')")
    op.create_check_constraint("ck_claim_workflow_pair","claims","(stage_id IS NULL)=(workflow_version IS NULL) AND (stage_id IS NULL)=(stage_entered_at IS NULL)")
    op.create_table("claim_events",
        sa.Column("organization_id",sa.String(36),primary_key=True),
        sa.Column("claim_id",sa.String(36),primary_key=True),
        sa.Column("revision",sa.Integer(),primary_key=True),
        sa.Column("kind",sa.String(30),nullable=False),
        sa.Column("reason",sa.Text(),nullable=False),
        sa.Column("document_id",sa.String(36)),
        sa.Column("document_version",sa.Integer()),
        sa.Column("before",sa.JSON(),nullable=False),
        sa.Column("after",sa.JSON(),nullable=False),
        sa.Column("actor_id",sa.String(36),nullable=False),
        sa.Column("created_at",sa.DateTime(timezone=True),nullable=False,server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id","claim_id"],["claims.organization_id","claims.id"],ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["organization_id","document_id","document_version"],["document_versions.organization_id","document_versions.document_id","document_versions.number"],ondelete="RESTRICT"),
        sa.CheckConstraint("(document_id IS NULL)=(document_version IS NULL)",name="ck_claim_event_doc"))
    op.create_index("ix_claim_stage","claims",["organization_id","stage_id","next_follow_up"])


def downgrade():
    raise RuntimeError("Restore a verified backup; tracking and incomplete claims cannot be discarded.")

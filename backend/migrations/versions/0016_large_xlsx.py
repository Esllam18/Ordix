"""Permit larger XLSX only, preserving the previous bounds for other types."""
from alembic import op

revision = "0016_large_xlsx"
down_revision = "0015_scope_areas"
branch_labels = None
depends_on = None

LIMIT = "size_bytes BETWEEN 1 AND CASE WHEN media_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' THEN 33554432 ELSE 10485760 END"


def upgrade():
    op.drop_constraint("ck_document_size", "documents", type_="check")
    op.create_check_constraint("ck_document_size", "documents", LIMIT)
    # 0008 declared an unnamed compound check. Resolve it from the actual table.
    op.execute("""DO $$
    DECLARE old_name text; matches integer;
    BEGIN
        SELECT count(*), min(conname) INTO matches, old_name
        FROM pg_constraint
        WHERE conrelid = 'document_versions'::regclass AND contype='c'
          AND pg_get_constraintdef(oid) LIKE '%size_bytes%'
          AND pg_get_constraintdef(oid) LIKE '%number%';
        IF matches <> 1 THEN
            RAISE EXCEPTION 'Unexpected document_versions size constraint; review migration';
        END IF;
        EXECUTE format('ALTER TABLE document_versions DROP CONSTRAINT %I', old_name);
    END $$;""")
    op.create_check_constraint("ck_version_number_size", "document_versions", "number BETWEEN 1 AND 100 AND " + LIMIT)


def downgrade():
    raise RuntimeError("Restore a verified backup; larger XLSX objects cannot be discarded.")

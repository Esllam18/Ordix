"""Reference scope candidates and tenant-isolated contract register foundation.

Reference records are research candidates, not an official scope hierarchy.
Organization scopes must be explicitly adopted or created by an authorized user.
"""
from alembic import op
import sqlalchemy as sa

revision = "0010_scope_contracts"
down_revision = "0009_storage_location"
branch_labels = None
depends_on = None

REFERENCE_ROWS = [
    {"code":"CAIRO","name_ar":"القاهرة","name_en":"Cairo","display_group":"Cairo","sources":["https://hotinformation.news/الشركة-المصرية-للاتصالات-16/","https://bid-book.com/archive/tender/69811-تنفيذ-عملية-شبكات-الالياف-الضوئية-داخل-المجتمعات-العمرانية-المغلقة"]},
    {"code":"E_CAIRO","name_ar":"شرق القاهرة","name_en":"East Cairo","display_group":"Cairo","sources":["https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/","https://www.elwatannews.com/news/details/674815"]},
    {"code":"W_CAIRO","name_ar":"غرب القاهرة","name_en":"West Cairo","display_group":"Cairo","sources":["https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/","https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"NEW_CAIRO","name_ar":"القاهرة الجديدة","name_en":"New Cairo","display_group":"Cairo","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"NAC","name_ar":"العاصمة الإدارية الجديدة","name_en":"New Administrative Capital","display_group":"Cairo","sources":["https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/"]},
    {"code":"GIZA","name_ar":"الجيزة","name_en":"Giza","display_group":"Cairo","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"GIZA_OCT","name_ar":"الجيزة وأكتوبر","name_en":"Giza and October","display_group":"Cairo","sources":["https://bid-book.com/archive/tender/69811-تنفيذ-عملية-شبكات-الالياف-الضوئية-داخل-المجتمعات-العمرانية-المغلقة"]},
    {"code":"E_DELTA","name_ar":"شرق الدلتا","name_en":"East Delta","display_group":"Delta","sources":["https://www.almasryalyoum.com/news/details/723810","https://www.scribd.com/document/879552740/"]},
    {"code":"E_DELTA_2","name_ar":"شرق الدلتا 2","name_en":"East Delta 2","display_group":"Delta","sources":["https://www.scribd.com/document/879552740/"]},
    {"code":"C_DELTA","name_ar":"وسط الدلتا","name_en":"Central Delta","display_group":"Delta","sources":["https://bid-book.com/archive/tender/90906-تنفيذ-عملية-ابرام-اتفاقية-اطارية-لتنفيذ-اعمال-اعادة-الشئ-لاصله-بقطاع-تنفيذ-شبكات-وسط-وغرب-الدلتا","https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"W_DELTA","name_ar":"غرب الدلتا","name_en":"West Delta","display_group":"Delta","sources":["https://bid-book.com/archive/tender/90906-تنفيذ-عملية-ابرام-اتفاقية-اطارية-لتنفيذ-اعمال-اعادة-الشئ-لاصله-بقطاع-تنفيذ-شبكات-وسط-وغرب-الدلتا","https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"EC_DELTA","name_ar":"شرق ووسط الدلتا","name_en":"East and Central Delta","display_group":"Delta","sources":["https://tenderseg.com/مناقصة-عامة-عن-عملية-لتنفيذ-اعمال-لصيانة-شبكات-تراسل-علي-مستوى-النطاقين"]},
    {"code":"ALEX","name_ar":"الإسكندرية","name_en":"Alexandria","display_group":"North Coast","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"N_COAST","name_ar":"الساحل الشمالي","name_en":"North Coast","display_group":"North Coast","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"BAHARI_ALEX_COAST","name_ar":"بحري والإسكندرية والساحل الشمالي","name_en":"Lower Egypt, Alexandria and North Coast","display_group":"North Coast","sources":["https://hotinformation.news/الشركة-المصرية-للاتصالات-16/"]},
    {"code":"W_DELTA_ALEX_COAST","name_ar":"غرب الدلتا والإسكندرية والساحل الشمالي","name_en":"West Delta, Alexandria and North Coast","display_group":"North Coast","sources":["https://tenderseg.com/مناقصة-عامة-عن-عملية-لتنفيذ-اعمال-لصيانة-شبكات-تراسل-علي-مستوى-النطاقين"]},
    {"code":"UPPER","name_ar":"قبلي","name_en":"Upper Egypt","display_group":"Upper Egypt","sources":["https://hotinformation.news/الشركة-المصرية-للاتصالات-16/","https://bid-book.com/archive/tender/69811-تنفيذ-عملية-شبكات-الالياف-الضوئية-داخل-المجتمعات-العمرانية-المغلقة"]},
    {"code":"N_UPPER","name_ar":"شمال الصعيد","name_en":"North Upper Egypt","display_group":"Upper Egypt","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"C_UPPER","name_ar":"وسط الصعيد","name_en":"Central Upper Egypt","display_group":"Upper Egypt","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"S_UPPER","name_ar":"جنوب الصعيد","name_en":"South Upper Egypt","display_group":"Upper Egypt","sources":["https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/","https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"NC_UPPER","name_ar":"شمال ووسط الصعيد","name_en":"North and Central Upper Egypt","display_group":"Upper Egypt","sources":["https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/"]},
    {"code":"CANAL","name_ar":"مدن القناة","name_en":"Canal Cities","display_group":"Canal and Sinai","sources":["https://hotinformation.news/الشركة-المصرية-للاتصالات-16/","https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/"]},
    {"code":"ISMAILIA","name_ar":"الإسماعيلية","name_en":"Ismailia","display_group":"Canal and Sinai","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"SUEZ","name_ar":"السويس","name_en":"Suez","display_group":"Canal and Sinai","sources":["https://www.almasryalyoum.com/news/details/723810"]},
    {"code":"SINAI_RED_SEA","name_ar":"سيناء والبحر الأحمر","name_en":"Sinai and Red Sea","display_group":"Canal and Sinai","sources":["https://hotinformation.news/الشركة-المصرية-للاتصالات-16/","https://arabtender.com/tenders/7-نطاقات-جديدة-من-المصرية-للاتصالات-لت/"]},
    {"code":"E_SECTORS","name_ar":"قطاعات المنطقة الشرقية","name_en":"Eastern Region Sectors","display_group":"Consulting","sources":["https://bid-book.com/archive/tender/69811-تنفيذ-عملية-شبكات-الالياف-الضوئية-داخل-المجتمعات-العمرانية-المغلقة"]},
    {"code":"W_SECTORS","name_ar":"قطاعات المنطقة الغربية","name_en":"Western Region Sectors","display_group":"Consulting","sources":["https://bid-book.com/archive/tender/69811-تنفيذ-عملية-شبكات-الالياف-الضوئية-داخل-المجتمعات-العمرانية-المغلقة"]},
    {"code":"QALYUBIA","name_ar":"القليوبية","name_en":"Qalyubia","display_group":"Delta","sources":["https://www.scribd.com/document/879552740/"]},
]


def upgrade() -> None:
    reference = op.create_table(
        "scope_reference_catalog",
        sa.Column("code", sa.String(64), primary_key=True),
        sa.Column("name_ar", sa.String(200), nullable=False),
        sa.Column("name_en", sa.String(200), nullable=False),
        sa.Column("display_group", sa.String(100), nullable=False),
        sa.Column("sources", sa.JSON(), nullable=False),
        sa.Column("status", sa.String(20), nullable=False, server_default="candidate"),
    )
    op.bulk_insert(reference, REFERENCE_ROWS)
    op.create_table(
        "organization_scopes",
        sa.Column("organization_id", sa.String(36), sa.ForeignKey("organizations.id", ondelete="RESTRICT"), primary_key=True),
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("reference_code", sa.String(64), sa.ForeignKey("scope_reference_catalog.code", ondelete="RESTRICT"), nullable=True),
        sa.Column("name_ar", sa.String(200), nullable=False),
        sa.Column("name_en", sa.String(200), nullable=True),
        sa.Column("active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint("organization_id", "reference_code", name="uq_org_scope_reference"),
        sa.CheckConstraint("length(trim(name_ar)) > 0", name="ck_org_scope_name"),
    )
    op.create_table(
        "contracts",
        sa.Column("organization_id", sa.String(36), sa.ForeignKey("organizations.id", ondelete="RESTRICT"), primary_key=True),
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("scope_id", sa.String(36), nullable=False),
        sa.Column("contract_number", sa.String(160), nullable=False),
        sa.Column("name", sa.String(240), nullable=True),
        sa.Column("contract_value", sa.Numeric(20, 4), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False, server_default="EGP"),
        sa.Column("start_date", sa.Date(), nullable=True),
        sa.Column("end_date", sa.Date(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["organization_id", "scope_id"], ["organization_scopes.organization_id", "organization_scopes.id"], ondelete="RESTRICT", name="fk_contract_org_scope"),
        sa.CheckConstraint("length(trim(contract_number)) > 0", name="ck_contract_number"),
        sa.CheckConstraint("contract_value >= 0", name="ck_contract_value"),
        sa.CheckConstraint("end_date IS NULL OR start_date IS NULL OR end_date >= start_date", name="ck_contract_dates"),
    )
    # Index, not uniqueness: numbering rules across scopes await actual contracts.
    op.create_index("ix_contract_org_number", "contracts", ["organization_id", "contract_number"])
    op.create_index("ix_contract_org_scope", "contracts", ["organization_id", "scope_id"])


def downgrade() -> None:
    raise RuntimeError("Restore a verified backup; contract and scope records must not be silently discarded.")

"""Extend research scope candidates; no automatic tenant adoption."""
from alembic import op
import sqlalchemy as sa

revision = "0012_scope_reference_extension"
down_revision = "0011_contract_document"
branch_labels = None
depends_on = None

ROWS = [
  {
    "code": "W_CAIRO_2",
    "name_ar": "غرب القاهرة – المنطقة الثانية",
    "name_en": "West Cairo – Area 2",
    "display_group": "Cairo",
    "sources": [
      "https://arabtender.com/tenders/6-نطاقات-جديدة-مناقصة-المصرية-للاتصا/"
    ],
    "status": "candidate"
  },
  {
    "code": "W_CAIRO_3",
    "name_ar": "غرب القاهرة – المنطقة الثالثة",
    "name_en": "West Cairo – Area 3",
    "display_group": "Cairo",
    "sources": [
      "https://arabtender.com/tenders/6-نطاقات-جديدة-مناقصة-المصرية-للاتصا/"
    ],
    "status": "candidate"
  },
  {
    "code": "W_CAIRO_4",
    "name_ar": "غرب القاهرة – المنطقة الرابعة",
    "name_en": "West Cairo – Area 4",
    "display_group": "Cairo",
    "sources": [
      "https://arabtender.com/tenders/6-نطاقات-جديدة-مناقصة-المصرية-للاتصا/"
    ],
    "status": "candidate"
  },
  {
    "code": "E_CAIRO_2",
    "name_ar": "شرق القاهرة – المنطقة الثانية",
    "name_en": "East Cairo – Area 2",
    "display_group": "Cairo",
    "sources": [
      "https://arabtender.com/tenders/6-نطاقات-جديدة-مناقصة-المصرية-للاتصا/"
    ],
    "status": "candidate"
  },
  {
    "code": "NEW_CAIRO_1",
    "name_ar": "القاهرة الجديدة – المنطقة الأولى",
    "name_en": "New Cairo – Area 1",
    "display_group": "Cairo",
    "sources": [
      "https://arabtender.com/tenders/6-نطاقات-جديدة-مناقصة-المصرية-للاتصا/"
    ],
    "status": "candidate"
  },
  {
    "code": "GIZA_1",
    "name_ar": "الجيزة – المنطقة الأولى",
    "name_en": "Giza – Area 1",
    "display_group": "Cairo",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "GIZA_2",
    "name_ar": "الجيزة – المنطقة الثانية",
    "name_en": "Giza – Area 2",
    "display_group": "Cairo",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "GIZA_3",
    "name_ar": "الجيزة – المنطقة الثالثة",
    "name_en": "Giza – Area 3",
    "display_group": "Cairo",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "OCTOBER",
    "name_ar": "أكتوبر",
    "name_en": "October",
    "display_group": "Cairo",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "CANAL_RED_SEA",
    "name_ar": "مدن القناة والبحر الأحمر",
    "name_en": "Canal Cities and Red Sea",
    "display_group": "Canal and Sinai",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "DELTA",
    "name_ar": "الدلتا",
    "name_en": "Delta",
    "display_group": "Delta",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "BAHARI",
    "name_ar": "بحري",
    "name_en": "Lower Egypt",
    "display_group": "Delta",
    "sources": [],
    "status": "candidate"
  },
  {
    "code": "CW_DELTA",
    "name_ar": "وسط وغرب الدلتا",
    "name_en": "Central and West Delta",
    "display_group": "Delta",
    "sources": [
      "https://bid-book.com/archive/tender/90906-تنفيذ-عملية-ابرام-اتفاقية-اطارية-لتنفيذ-اعمال-اعادة-الشئ-لاصله-بقطاع-تنفيذ-شبكات-وسط-وغرب-الدلتا"
    ],
    "status": "candidate"
  },
  {
    "code": "EW_CAIRO",
    "name_ar": "شرق وغرب القاهرة",
    "name_en": "East and West Cairo",
    "display_group": "Cairo",
    "sources": [],
    "status": "candidate"
  }
]


def upgrade():
    table = sa.table("scope_reference_catalog",
        sa.column("code", sa.String()), sa.column("name_ar", sa.String()),
        sa.column("name_en", sa.String()), sa.column("display_group", sa.String()),
        sa.column("sources", sa.JSON()), sa.column("status", sa.String()))
    op.bulk_insert(table, ROWS)


def downgrade():
    raise RuntimeError("Restore a verified backup; adopted reference records must not be silently discarded.")

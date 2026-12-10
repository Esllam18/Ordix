"""Default workflow recovered from Optimum Claims V33, not live legacy settings."""
from copy import deepcopy

VERSION = "ordix-owner-v33-2"
PHASES = ("تحت التنفيذ", "تحت الإعداد", "تحت الاعتماد", "تحت المراجعة", "معتمد")
STAGES = [
  {
    "id": "field-survey",
    "position": 1,
    "name_ar": "حصر الأعمال بالموقع",
    "name_en": "Field survey",
    "phase_ar": "تحت الإعداد",
    "owner_ar": "الموقع",
    "sla_days": 2,
    "legacy_approval_role": "tracker",
    "legacy_required_fields": [
      "contract_number",
      "governorate",
      "village"
    ],
    "required_documents_ar": [
      "محضر الحصر"
    ]
  },
  {
    "id": "claim-preparation",
    "position": 2,
    "name_ar": "إعداد المستخلص",
    "name_en": "Claim preparation",
    "phase_ar": "تحت الإعداد",
    "owner_ar": "المكتب الفني",
    "sla_days": 3,
    "legacy_approval_role": "tracker",
    "legacy_required_fields": [
      "contract_number",
      "amount"
    ],
    "required_documents_ar": [
      "مسودة المستخلص"
    ]
  },
  {
    "id": "execution-supervisor",
    "position": 3,
    "name_ar": "مشرف تنفيذ",
    "name_en": "Execution supervisor",
    "phase_ar": "تحت الاعتماد",
    "owner_ar": "مدير المشروع",
    "sla_days": 2,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "assigned_user_id",
      "next_follow_up"
    ],
    "required_documents_ar": [
      "اعتماد المشرف"
    ]
  },
  {
    "id": "execution-manager",
    "position": 4,
    "name_ar": "مدير تنفيذ",
    "name_en": "Execution manager",
    "phase_ar": "تحت الاعتماد",
    "owner_ar": "مدير المشروع",
    "sla_days": 2,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "required_action"
    ],
    "required_documents_ar": [
      "اعتماد مدير التنفيذ"
    ]
  },
  {
    "id": "general-execution",
    "position": 5,
    "name_ar": "مدير عام تنفيذ",
    "name_en": "General execution manager",
    "phase_ar": "تحت المراجعة",
    "owner_ar": "الإدارة التنفيذية",
    "sla_days": 2,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "internal_invoice_number"
    ],
    "required_documents_ar": [
      "توقيع مدير عام التنفيذ"
    ]
  },
  {
    "id": "technical-review",
    "position": 6,
    "name_ar": "مراجعة فنية",
    "name_en": "Technical review",
    "phase_ar": "تحت المراجعة",
    "owner_ar": "المكتب الفني",
    "sla_days": 4,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "assignment_order_number"
    ],
    "required_documents_ar": [
      "مراجعة فنية"
    ]
  },
  {
    "id": "financial-review",
    "position": 7,
    "name_ar": "مراجعة مالية",
    "name_en": "Financial review",
    "phase_ar": "تحت المراجعة",
    "owner_ar": "المراجعة المالية",
    "sla_days": 3,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "amount",
      "internal_invoice_number"
    ],
    "required_documents_ar": [
      "مراجعة مالية"
    ]
  },
  {
    "id": "commercial-gm",
    "position": 8,
    "name_ar": "مدير عام تجاري",
    "name_en": "Commercial general manager",
    "phase_ar": "تحت المراجعة",
    "owner_ar": "الإدارة التجارية",
    "sla_days": 2,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "contract_number"
    ],
    "required_documents_ar": [
      "اعتماد تجاري"
    ]
  },
  {
    "id": "sector-head",
    "position": 9,
    "name_ar": "رئيس قطاع",
    "name_en": "Sector head",
    "phase_ar": "تحت المراجعة",
    "owner_ar": "رئاسة القطاع",
    "sla_days": 2,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "required_action"
    ],
    "required_documents_ar": [
      "اعتماد رئيس القطاع"
    ]
  },
  {
    "id": "stores-purchases",
    "position": 10,
    "name_ar": "مخازن ومشتريات",
    "name_en": "Stores and purchasing review",
    "phase_ar": "معتمد",
    "owner_ar": "المخازن والمشتريات",
    "sla_days": 3,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "assignment_order_number"
    ],
    "required_documents_ar": [
      "مراجعة المخازن والمشتريات"
    ]
  },
  {
    "id": "finance",
    "position": 11,
    "name_ar": "المالية",
    "name_en": "Finance",
    "phase_ar": "معتمد",
    "owner_ar": "المالية",
    "sla_days": 4,
    "legacy_approval_role": "manager",
    "legacy_required_fields": [
      "internal_invoice_number",
      "amount"
    ],
    "required_documents_ar": [
      "أمر صرف"
    ]
  }
]

# Owner correction: execution precedes preparation. No verified target or
# approval requirements for this phase; do not infer them from V33.
STAGES = [{
    "id": "under-execution",
    "position": 1,
    "name_ar": "تحت التنفيذ",
    "name_en": "Under execution",
    "phase_ar": "تحت التنفيذ",
    "owner_ar": "",
    "sla_days": None,
    "legacy_approval_role": None,
    "legacy_required_fields": [],
    "required_documents_ar": [],
}, *[{**s, "position": s["position"]+1} for s in STAGES]]


def workflow_template():
    return {"version": VERSION, "phases": list(PHASES),
            "stages": deepcopy(STAGES), "approval_enabled": False,
            "source": "Optimum Claims V33 default smart-ops configuration + owner correction",
            "sla_is_target": True}


def stage_neighbors(stage_id):
    ids=[s["id"] for s in STAGES]
    if stage_id not in ids:
        raise ValueError("Unknown workflow stage")
    i=ids.index(stage_id)
    return {"previous":ids[i-1] if i else None,
            "next":ids[i+1] if i+1<len(ids) else None}

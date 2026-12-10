from collections import Counter
import pytest
from app.modules.contracts.claim_workflow import workflow_template,stage_neighbors
from app.modules.contracts.claim_types import claim_types
from app.modules.contracts.claim_domain import ClaimInput
from pydantic import ValidationError
from uuid import uuid4
from datetime import date


def test_owner_corrected_stages_and_targets():
    t=workflow_template()
    assert len(t["stages"])==12
    assert list(Counter(s["phase_ar"] for s in t["stages"]).values())==[1,2,2,5,2]
    assert [s["sla_days"] for s in t["stages"]]==[None,2,3,2,2,2,4,3,2,2,3,4]
    assert sum(s["sla_days"] for s in t["stages"] if s["sla_days"] is not None)==29
    assert len({s["id"] for s in t["stages"]})==12
    assert not t["approval_enabled"]


def test_order_and_boundaries():
    assert stage_neighbors("under-execution")=={"previous":None,"next":"field-survey"}
    assert stage_neighbors("field-survey")=={"previous":"under-execution","next":"claim-preparation"}
    assert stage_neighbors("sector-head")=={"previous":"commercial-gm","next":"stores-purchases"}
    assert stage_neighbors("finance")=={"previous":"stores-purchases","next":None}
    with pytest.raises(ValueError):
        stage_neighbors("unknown")


def test_copy_does_not_change_template():
    workflow_template()["stages"][0]["sla_days"]=999
    assert workflow_template()["stages"][0]["sla_days"] is None


def test_types_preserve_owner_labels_and_custom():
    catalog=claim_types()
    assert catalog["custom_allowed"]
    assert {r["ar"] for r in catalog["types"] if r["source"]=="owner"}=={"مدني","كهربي (تركيبات)","كهربي ومدني","إعادة الشيء لأصله","رئيسي","رئيسي مدني"}
    fields=dict(work_order_id=uuid4(),number="01",claim_date=date(2026,12,10),gross_value="100")
    assert ClaimInput(**fields).claim_type is None
    assert ClaimInput(**fields,claim_type=" نوع خاص ").claim_type=="نوع خاص"
    with pytest.raises(ValidationError):
        ClaimInput(**fields,claim_type=" ")

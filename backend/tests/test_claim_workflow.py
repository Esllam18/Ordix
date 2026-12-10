from collections import Counter
import pytest
from app.modules.contracts.claim_workflow import workflow_template,stage_neighbors


def test_recovered_stages_and_targets():
    t=workflow_template()
    assert len(t["stages"])==11
    assert list(Counter(s["phase_ar"] for s in t["stages"]).values())==[2,2,5,2]
    assert [s["sla_days"] for s in t["stages"]]==[2,3,2,2,2,4,3,2,2,3,4]
    assert sum(s["sla_days"] for s in t["stages"])==29
    assert len({s["id"] for s in t["stages"]})==11
    assert not t["approval_enabled"]


def test_order_and_boundaries():
    assert stage_neighbors("field-survey")=={"previous":None,"next":"claim-preparation"}
    assert stage_neighbors("sector-head")=={"previous":"commercial-gm","next":"stores-purchases"}
    assert stage_neighbors("finance")=={"previous":"stores-purchases","next":None}
    with pytest.raises(ValueError):
        stage_neighbors("unknown")


def test_copy_does_not_change_template():
    workflow_template()["stages"][0]["sla_days"]=999
    assert workflow_template()["stages"][0]["sla_days"]==2

from datetime import datetime,timedelta,timezone
import pytest
from app.modules.contracts.claim_tracking import transition,tracking_state
from app.modules.contracts.claim_workflow import VERSION

NOW=datetime(2026,12,10,tzinfo=timezone.utc)


def row(stage="under-execution",**kw):
    return dict(status="draft",stage_id=stage,workflow_version=VERSION,stage_entered_at=NOW-timedelta(days=6),workflow_completed_at=None) | kw


def test_execution_has_no_invented_deadline():
    result=tracking_state(row(),NOW)
    assert result["elapsed_days"]==6 and result["delay_days"] is None
    assert not result["overdue"]


def test_evidence_and_no_skip():
    assert transition(row(),"advance",None,False,NOW)["stage_id"]=="field-survey"
    with pytest.raises(ValueError):
        transition(row("field-survey"),"advance",None,False,NOW)
    with pytest.raises(ValueError):
        transition(row(),"advance","finance",True,NOW)
    assert transition(row("field-survey"),"advance",None,True,NOW)["stage_id"]=="claim-preparation"


def test_return_and_completion():
    assert transition(row("field-survey"),"return",None,False,NOW)["stage_id"]=="under-execution"
    with pytest.raises(ValueError):
        transition(row("sector-head"),"advance",None,True,NOW)
    assert transition(row("sector-head",status="issued"),"advance",None,True,NOW)["stage_id"]=="stores-purchases"
    assert transition(row("finance",status="issued"),"finish",None,True,NOW)["workflow_completed_at"]==NOW


def test_untracked_and_overdue():
    assert tracking_state(row(None,workflow_version=None,stage_entered_at=None),NOW)["stage"] is None
    assert tracking_state(row("technical-review"),NOW)["delay_days"]==2
    assert tracking_state(row("technical-review"),NOW)["overdue"]
    assert transition(row(None,workflow_version=None),"initialize","technical-review",True,NOW)["stage_id"]=="technical-review"
    with pytest.raises(ValueError):
        transition(row(None,workflow_version=None),"initialize","technical-review",False,NOW)


def test_initialization_cannot_mark_draft_as_approved_phase():
    with pytest.raises(ValueError):
        transition(row(None,workflow_version=None),"initialize","finance",True,NOW)

from datetime import datetime
from .claim_workflow import VERSION, STAGES, stage_neighbors

BY_ID={s["id"]:s for s in STAGES}


def tracking_state(row, now):
    stage=BY_ID.get(row.get("stage_id")) if row.get("workflow_version")==VERSION else None
    entered=row.get("stage_entered_at")
    completed=row.get("workflow_completed_at")
    days=max(0,((completed or now)-entered).days) if entered else None
    target=stage["sla_days"] if stage else None
    delay=max(0,days-target) if days is not None and target is not None else None
    follow=row.get("next_follow_up")
    return {"stage":stage,"elapsed_days":days,"delay_days":delay,"completed":completed is not None,
            "overdue":bool(not completed and delay is not None and delay>0),
            "follow_up_due":bool(not completed and follow and follow<=now.date()),
            "neighbors":stage_neighbors(stage["id"]) if stage else None}


def transition(row, action, selected, has_evidence, now):
    if row["status"]=="cancelled":
        raise ValueError("Cancelled claim")
    current=row.get("stage_id")
    if action=="initialize":
        if current or selected not in BY_ID or (selected!="under-execution" and not has_evidence):
            raise ValueError("Invalid initialization")
        if selected in ("stores-purchases","finance") and row["status"] not in ("issued","approved"):
            raise ValueError("Issued financial record required")
        return {"workflow_version":VERSION,"stage_id":selected,"stage_entered_at":now}
    if row.get("workflow_version")!=VERSION or current not in BY_ID or row.get("workflow_completed_at"):
        raise ValueError("Tracking unavailable or complete")
    if selected is not None:
        raise ValueError("Cannot skip stages")
    stage=BY_ID[current]
    neighbors=stage_neighbors(current)
    if action=="request_completion":
        return {}
    if action=="return" and neighbors["previous"]:
        return {"stage_id":neighbors["previous"],"stage_entered_at":now}
    if action not in ("advance","finish"):
        raise ValueError("Invalid transition")
    if stage["required_documents_ar"] and not has_evidence:
        raise ValueError("Evidence required")
    if action=="finish":
        if neighbors["next"] or row["status"] not in ("issued","approved"):
            raise ValueError("Cannot finish")
        return {"workflow_completed_at":now}
    if not neighbors["next"]:
        raise ValueError("Use finish")
    if neighbors["next"]=="stores-purchases" and row["status"] not in ("issued","approved"):
        raise ValueError("Issued financial record required")
    return {"stage_id":neighbors["next"],"stage_entered_at":now}

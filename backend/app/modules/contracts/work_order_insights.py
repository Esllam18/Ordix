from decimal import Decimal
from .timing import suggested_end


def review_order(contract, orders, body, coverage, area_linked):
    """Review facts; do not infer surcharge or financial entitlement."""
    alerts=[]
    def add(code,severity="review"):
        alerts.append({"code":code,"severity":severity})
    scope=str(body.scope_id or contract["scope_id"])
    if scope not in coverage:
        add("scope_not_explicit")
    if body.area_id and not area_linked:
        add("area_not_linked")
    if body.scope_assessment=="undetermined":
        add("scope_unreviewed")
    if body.scope_assessment=="outside":
        add("outside_scope")
    if contract["status"] != "active":
        add("contract_not_active","high")
    if not body.document_id:
        add("document_missing")
    if body.start_date and contract["start_date"] and body.start_date<contract["start_date"]:
        add("before_contract_start","high")
    if body.end_date and contract["end_date"] and body.end_date>contract["end_date"]:
        add("after_contract_end","high")
    candidate=suggested_end(body.start_date,body.duration,body.duration_unit,body.end_convention)
    if candidate and body.end_date and candidate!=body.end_date:
        add("end_difference")
    committed=[o for o in orders if o["status"] in ("issued","completed")]
    draft_count=sum(o["status"]=="draft" for o in orders)
    comparable=contract["amount_basis"]!="unknown" and all(
        o["currency"]==contract["currency"] and o["amount_basis"]==contract["amount_basis"] for o in committed)
    value=contract["contract_value"]
    total=sum((o["current_value"] for o in committed),Decimal(0)) if comparable else None
    after=total+body.current_value if total is not None else None
    ratio=None if after is None or value<=0 else after/value*100
    if not comparable:
        add("incomparable_amounts","high")
    elif after>value:
        add("contract_overrun","high")
    elif ratio is not None and ratio>=90:
        add("contract_near_limit","warning")
    elif ratio is not None and ratio>=80:
        add("contract_early_warning","warning")
    def fmt(v):
        return None if v is None else format(v,"f")
    return {"currency":contract["currency"],"amount_basis":contract["amount_basis"],
        "contract_value":fmt(value),"committed_value":fmt(total),"remaining_before":fmt(None if total is None else value-total),
        "projected_value":fmt(after),"remaining_after":fmt(None if after is None else value-after),
        "order_share_percent":fmt(body.current_value/value*100 if comparable and value>0 else None),
        "projected_percent":fmt(ratio.quantize(Decimal("0.01")) if ratio is not None else None),
        "draft_count":draft_count,"included_order_count":len(committed),
        "suggested_end":candidate.isoformat() if candidate else None,"alerts":alerts,
        "requires_review":bool(alerts)}

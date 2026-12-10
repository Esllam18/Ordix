from decimal import Decimal

EFFECTIVE=("issued","approved")


def money(v):
    return None if v is None else format(v,"f")


def claim_balance(order, claims):
    rows=[r for r in claims if r["status"] in EFFECTIVE]
    basis=order["amount_basis"]
    key={"before_tax":"net_value","including_tax":"gross_value"}.get(basis)
    comparable=key is not None and all(r["currency"]==order["currency"] and r.get(key) is not None for r in rows)
    total=sum((r[key] for r in rows),Decimal(0)) if comparable else None
    value=order["current_value"]
    percent=total/value*100 if total is not None and value>0 else None
    return {"currency":order["currency"],"amount_basis":basis,"order_value":money(value),
        "effective_value":money(total),"remaining_value":money(value-total if total is not None else None),
        "percent":money(percent.quantize(Decimal("0.01")) if percent is not None else None),
        "effective_count":len(rows),"approved_count":sum(r["status"]=="approved" for r in rows),
        "draft_count":sum(r["status"]=="draft" for r in claims),"comparable":comparable,
        "overrun":None if total is None else total>value}


def review_claim(order, claims, body, today):
    before=claim_balance(order,claims)
    after=claim_balance(order,[*claims,{**body.model_dump(),"status":"issued","currency":order["currency"]}])
    alerts=[]
    def add(code,severity="review"):
        alerts.append({"code":code,"severity":severity})
    if order["status"] not in ("issued","completed"):
        add("po_not_issued","high")
    if body.claim_date is not None and body.claim_date>today:
        add("future_claim_date","high")
    if body.number is None or body.claim_date is None or body.gross_value is None:
        add("claim_identity_incomplete")
    if not body.document_id:
        add("claim_document_missing")
    if body.net_value is None:
        add("tax_split_missing")
    # Billing date can be later than completion. Compare work period, not invoice date.
    if body.period_start and order["start_date"] and body.period_start<order["start_date"]:
        add("period_before_po","high")
    if body.period_end and order["end_date"] and body.period_end>order["end_date"]:
        add("period_after_po","high")
    if not after["comparable"]:
        add("claim_incomparable","high")
    elif after["overrun"]:
        add("claim_overrun","high")
    elif after["percent"] is not None and Decimal(after["percent"])>=90:
        add("claim_near_limit","warning")
    elif after["percent"] is not None and Decimal(after["percent"])>=80:
        add("claim_early_warning","warning")
    return {"before":before,"after":after,"alerts":alerts,"requires_review":bool(alerts),
            "item_analysis":None,"allowance_analysis":None}

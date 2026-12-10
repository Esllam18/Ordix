"""Reconcile already-recorded pre-tax value; never post an allowance automatically."""
from decimal import Decimal, ROUND_HALF_UP, localcontext
from hashlib import sha256
import json


def header_fingerprint(claim):
    keys=("work_order_id","currency","number","claim_date","period_start","period_end","net_value","tax_value","gross_value","document_id","document_version")
    return sha256(json.dumps({k:claim.get(k) for k in keys},sort_keys=True,default=str).encode()).hexdigest()


def reconcile(claim,order,base_work,other_adjustments,entries):
    """entries: reviewed rule dicts and explicit eligible bases; no compounding."""
    if claim["net_value"] is None:
        raise ValueError("Known pre-tax claim value required")
    kinds=set()
    components=[]
    with localcontext() as ctx:
        ctx.prec=80
        for rule,entry in entries:
            kind=rule["kind"]
            if kind in kinds:
                raise ValueError("Only one rule per allowance type")
            kinds.add(kind)
            if rule["contract_id"]!=order["contract_id"] or rule["work_order_id"] not in (None,order["id"]):
                raise ValueError("Rule outside parent context")
            if kind=="outside_scope" and order["scope_assessment"]!="outside":
                raise ValueError("Recorded outside-scope decision required")
            d=entry.effective_date
            if d<rule["effective_from"] or (rule["effective_to"] and d>rule["effective_to"]):
                raise ValueError("Rule not effective")
            # Do not assume a billing date is an execution date.
            if not claim["period_start"] or not claim["period_end"] or not claim["period_start"]<=d<=claim["period_end"]:
                raise ValueError("Known work period and effective date within it required")
            if entry.eligible_base>base_work:
                raise ValueError("Eligible base exceeds base work; compounding not supported")
            value=(entry.eligible_base*rule["percent"]/Decimal(100)).quantize(Decimal("0.0001"),rounding=ROUND_HALF_UP)
            components.append({"kind":kind,"rule_id":rule["id"],"level":"work_order" if rule["work_order_id"] else "contract",
                "percent":format(rule["percent"],"f"),"eligible_base":format(entry.eligible_base,"f"),
                "amount":format(value,"f"),"effective_date":d.isoformat(),"basis_evidence":entry.basis_evidence,
                "reference":rule["reference"],"document_id":rule["document_id"],"document_version":rule["document_version"]})
        total=sum((Decimal(x["amount"]) for x in components),Decimal(0))
        calculated=base_work+other_adjustments+total
        difference=claim["net_value"]-calculated
        return {"currency":claim["currency"],"basis":"before_tax","base_work":format(base_work,"f"),
            "other_adjustments":format(other_adjustments,"f"),"allowance_total":format(total,"f"),
            "recorded_net":format(claim["net_value"],"f"),"reconciled_net":format(calculated,"f"),
            "difference":format(difference,"f"),"balanced":difference==0,"components":components,
            "rounding":"half_up_4dp","changes_financial_totals":False}

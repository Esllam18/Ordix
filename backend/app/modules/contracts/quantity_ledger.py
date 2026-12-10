"""Coverage-aware live quantity analysis, not historical chronological attribution."""
from decimal import Decimal,localcontext
from .quantity_overrun import analyze_item


def compare_live(items, effective_claims, reviewed_sets, line_quantities, current_id=None, proposed=None, proposed_complete=False):
    """No missing effective claim may be silently treated as zero.

    effective_claims contains all issued/approved IDs. reviewed_sets maps ID to
    reviewed completeness, lines are keyed by (claim ID, PO item ID).
    Caller must verify completeness against the current approved item catalog.
    With a current claim, other effective records form the base, regardless of date.
    Without one, report the current live total. A partial current set is not a forecast.
    """
    other=[x for x in effective_claims if x!=current_id]
    missing=[x for x in other if not reviewed_sets.get(x,False)]
    result=[]
    with localcontext() as ctx:
        ctx.prec=80
        for item in items:
            iid=item["id"]
            known=sum((line_quantities.get((cid,iid),Decimal(0)) for cid in other),Decimal(0))
            previous=known if not missing else None
            current=Decimal(0) if current_id is None else ((proposed or {}).get(iid,Decimal(0)) if proposed_complete else None)
            r=analyze_item(item["quantity"],item["tolerance_percent"],previous,current,item["rate"] if item["rate_basis"]!="unknown" else None)
            result.append({"item_id":iid,"code":item["code"],"unit":item["unit"],"rate_basis":item["rate_basis"],
                "known_other_quantity":format(known,"f"),"missing_other_claim_count":len(missing),
                "current_complete":current_id is None or proposed_complete,**r})
    return {"effective_claim_count":len(effective_claims),"other_claim_count":len(other),
            "incomplete_other_claim_count":len(missing),"current_complete":current_id is None or proposed_complete,
            "items":result,"chronological_attribution":False}

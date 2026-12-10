"""Contract quantity allocation, independently from claim consumption and tolerance."""
from decimal import Decimal, localcontext
from collections import defaultdict
from hashlib import sha256
import json


def catalog_fingerprint(items):
    # Reviewed rows are immutable. A new item invalidates the old attestation.
    return sha256(json.dumps(sorted(r["id"] for r in items),separators=(",",":")).encode()).hexdigest()


def compare_contract_items(contract_items, orders, po_items, attestations):
    """Only issued/completed orders allocate quantities; partial data is a lower bound."""
    committed={r["id"]:r for r in orders if r["status"] in ("issued","completed")}
    by_order=defaultdict(list)
    by_item=defaultdict(list)
    for r in po_items:
        if r["work_order_id"] in committed:
            by_order[r["work_order_id"]].append(r)
            by_item[r["contract_item_id"]].append(r)
    incomplete=[oid for oid in committed if attestations.get(oid)!=catalog_fingerprint(by_order[oid])]
    result=[]
    with localcontext() as ctx:
        ctx.prec=80
        for item in contract_items:
            contributions=by_item[item["id"]]
            comparable=[r for r in contributions if r["unit"].strip()==item["unit"].strip() and r["quantity"] is not None]
            known=sum((r["quantity"] for r in comparable),Decimal(0))
            unknown=len(contributions)-len(comparable)
            authorized=item["quantity"]
            complete=not incomplete and unknown==0
            difference=authorized-known if authorized is not None else None
            proven_excess=max(Decimal(0),-difference) if difference is not None else None
            remaining=difference if complete else None
            rate_diff=sum(r["rate"] is not None and item["rate"] is not None and
                r["rate_basis"]==item["rate_basis"]!="unknown" and
                committed[r["work_order_id"]]["currency"]==item["currency"] and r["rate"]!=item["rate"] for r in contributions)
            def fmt(v):
                return None if v is None else format(v,"f")
            result.append({"item_id":item["id"],"code":item["code"],"description":item["description"],"unit":item["unit"],
                "contract_quantity":fmt(authorized),"known_allocated":fmt(known),"allocated_quantity":fmt(known if complete else None),
                "remaining_quantity":fmt(remaining),"minimum_excess":fmt(proven_excess),
                "allocation_complete":complete,"unknown_contributions":unknown,"rate_difference_count":rate_diff,
                "orders":[{"id":r["work_order_id"],"number":committed[r["work_order_id"]]["number"],
                           "quantity":fmt(r["quantity"]),"unit":r["unit"],"rate":fmt(r["rate"])} for r in contributions]})
    return {"committed_order_count":len(committed),"incomplete_order_count":len(incomplete),
            "incomplete_orders":[{"id":oid,"number":committed[oid]["number"]} for oid in incomplete],
            "draft_order_count":sum(r["status"]=="draft" for r in orders),
            "contract_catalog_complete":False,"items":result}

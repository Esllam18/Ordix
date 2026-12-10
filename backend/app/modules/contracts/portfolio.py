from collections import defaultdict
from decimal import Decimal
from datetime import date
from .allocation import allocation


def portfolio_summary(rows, today: date, orders_by_contract=None, *, alert_limit=30):
    """Read model only. Never mix currencies, tax bases, or cancelled records."""
    totals = defaultdict(lambda: {"count": 0, "current_value": Decimal(0)})
    counts = defaultdict(int)
    alerts = []
    po_groups=defaultdict(lambda: {"contract_value":Decimal(0),"committed_value":Decimal(0),"count":0})
    po_excluded=0
    for r in rows:
        status = r["status"]
        counts[status] += 1
        if status not in ("active", "suspended"):
            continue
        basis = r["amount_basis"]
        if basis != "unknown":
            key = (r["currency"], basis)
            totals[key]["count"] += 1
            totals[key]["current_value"] += r["contract_value"]
        def add(code, severity, **evidence):
            alerts.append({"contract_id":r["id"],"contract_number":r["contract_number"],
                "name":r["name"],"code":code,"severity":severity,"evidence":evidence})
        if orders_by_contract is not None:
            metric=allocation(r,orders_by_contract.get(r["id"],[]))
            if metric["comparable"]:
                group=po_groups[(r["currency"],basis)]
                group["count"]+=1
                group["contract_value"]+=r["contract_value"]
                group["committed_value"]+=Decimal(metric["committed_value"])
                if metric["overrun"]:
                    add("po_overrun","high",amount=format(-Decimal(metric["remaining_value"]),"f"))
                elif metric["allocated_percent"] is not None and Decimal(metric["allocated_percent"])>=90:
                    add("po_near_limit","warning")
            else:
                po_excluded+=1
                add("po_incomparable","review")
        if basis == "unknown":
            add("basis_unknown","review")
        if r["original_value"] is None:
            add("original_unknown","review")
        if r["opening_difference"] is not None and r["opening_difference"] != 0:
            add("opening_difference","review",amount=format(r["opening_difference"],"f"))
        if not r["document_id"]:
            add("contract_document_missing","review")
        if not r["boq_document_id"]:
            add("boq_missing","review")
        if status == "active":
            if not r["end_date"]:
                add("end_unknown","review")
            else:
                days = (r["end_date"] - today).days
                if days < 0:
                    add("past_end","high",days=days)
                elif days <= 30:
                    add("end_soon","warning",days=days)
    rank = {"high":0,"warning":1,"review":2}
    alerts.sort(key=lambda a:(rank[a["severity"]],a["evidence"].get("days",999999),a["contract_id"],a["code"]))
    po_metrics=None if orders_by_contract is None else {"excluded_contracts":po_excluded,"groups":[
        {"currency":k[0],"amount_basis":k[1],"count":v["count"],"contract_value":format(v["contract_value"],"f"),
        "committed_value":format(v["committed_value"],"f"),"remaining_value":format(v["contract_value"]-v["committed_value"],"f")}
        for k,v in sorted(po_groups.items())]}
    return {"as_of":today.isoformat(),"contract_count":len(rows),"status_counts":dict(counts),
        "included_count":sum(v["count"] for v in totals.values()),
        "groups":[{"currency":k[0],"amount_basis":k[1],"count":v["count"],"current_value":format(v["current_value"],"f")} for k,v in sorted(totals.items())],
        "alert_count":len(alerts),"alerts":alerts[:alert_limit],"po_metrics":po_metrics,"claim_metrics":None}

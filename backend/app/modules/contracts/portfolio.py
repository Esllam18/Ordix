from collections import defaultdict
from decimal import Decimal
from datetime import date


def portfolio_summary(rows, today: date):
    """Read model only. Never mix currencies, tax bases, or cancelled records."""
    totals = defaultdict(lambda: {"count": 0, "current_value": Decimal(0)})
    counts = defaultdict(int)
    alerts = []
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
    return {"as_of":today.isoformat(),"contract_count":len(rows),"status_counts":dict(counts),
        "included_count":sum(v["count"] for v in totals.values()),
        "groups":[{"currency":k[0],"amount_basis":k[1],"count":v["count"],"current_value":format(v["current_value"],"f")} for k,v in sorted(totals.items())],
        "alert_count":len(alerts),"alerts":alerts[:30],"po_metrics":None,"claim_metrics":None}

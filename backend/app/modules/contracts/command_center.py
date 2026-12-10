"""Decision-first read model. Unknown coverage is not zero, and approval is not payment."""
from collections import Counter, defaultdict
from decimal import Decimal, localcontext
from .portfolio import portfolio_summary
from .claim_insights import claim_balance
from .claim_tracking import tracking_state
from .claim_workflow import PHASES
from .contract_quantity_allocation import catalog_fingerprint
from .allowance_math import header_fingerprint


def command_center(contracts, orders, claims, items, catalog_reviews, quantity_sets, quantity_totals, allowance_reviews, now, *, severity="all", entity="all", offset=0, limit=40):
    contracts_by_id={x["id"]:x for x in contracts}
    live_orders=[o for o in orders if o["status"]!="cancelled" and contracts_by_id[o["contract_id"]]["status"]!="cancelled"]
    order_map={o["id"]:o for o in live_orders}
    live_claims=[c for c in claims if c["status"]!="cancelled" and c["work_order_id"] in order_map]
    by_contract=defaultdict(list)
    by_order=defaultdict(list)
    item_groups=defaultdict(list)
    for o in orders:
        by_contract[o["contract_id"]].append(o)
    for c in live_claims:
        by_order[c["work_order_id"]].append(c)
    for i in items:
        item_groups[i["work_order_id"]].append(i)
    with localcontext() as ctx:
        ctx.prec=80
        portfolio=portfolio_summary(contracts,now.date(),by_contract,alert_limit=None)
        alerts=[]
        def add(kind,row,code,level,**evidence):
            if kind=="contract":
                contract=row
                order=None
            elif kind=="work_order":
                order=row
                contract=contracts_by_id[row["contract_id"]]
            else:
                order=order_map[row["work_order_id"]]
                contract=contracts_by_id[order["contract_id"]]
            alerts.append({"entity":kind,"id":row["id"],"contract_id":contract["id"],"contract_number":contract["contract_number"],
                "work_order_id":order["id"] if order else None,"work_order_number":order["number"] if order else None,
                "claim_number":row.get("number") if kind=="claim" else None,"code":code,"severity":level,"evidence":evidence})
        for a in portfolio["alerts"]:
            contract=contracts_by_id[a["contract_id"]]
            evidence=dict(a["evidence"])
            if "amount" in evidence:
                evidence.update(currency=contract["currency"],amount_basis=contract["amount_basis"])
            add("contract",contract,a["code"],a["severity"],**evidence)
        for contract in contracts:
            if contract["status"]=="cancelled":
                linked=[o for o in by_contract[contract["id"]] if o["status"]!="cancelled"]
                if linked:
                    add("contract",contract,"cancelled_parent_conflict","high",order_count=len(linked))
        phase_counts=Counter()
        untracked=overdue=follow_up=finished=0
        groups=defaultdict(lambda:{"order_count":0,"order_value":Decimal(0),"claim_value":Decimal(0)})
        excluded_orders=0
        for c in live_claims:
            track=tracking_state(c,now)
            stage=track["stage"]
            if stage:
                phase_counts[stage["phase_ar"]]+=1
            else:
                untracked+=1
                add("claim",c,"claim_untracked","review")
            if track["overdue"]:
                overdue+=1
                add("claim",c,"claim_overdue","high",days=track["delay_days"],stage=stage["name_ar"])
            if track["follow_up_due"]:
                follow_up+=1
                add("claim",c,"follow_up_due","warning",date=c["next_follow_up"].isoformat())
            finished+=track["completed"]
            if c["status"] in ("issued","approved"):
                if not c["document_id"]:
                    add("claim",c,"claim_evidence_missing","review")
                old=allowance_reviews.get(c["id"])
                if old and (old["claim_fingerprint"]!=header_fingerprint(c) or old["scope_assessment"]!=order_map[c["work_order_id"]]["scope_assessment"]):
                    add("claim",c,"allowance_review_stale","review")
        for o in live_orders:
            if o["status"] not in ("issued","completed"):
                continue
            related=by_order[o["id"]]
            metric=claim_balance(o,related)
            if metric["comparable"]:
                group=groups[(o["currency"],o["amount_basis"])]
                group["order_count"]+=1
                group["order_value"]+=o["current_value"]
                group["claim_value"]+=Decimal(metric["effective_value"])
                if metric["overrun"]:
                    add("work_order",o,"claim_overrun","high",amount=format(-Decimal(metric["remaining_value"]),"f"),currency=o["currency"],amount_basis=o["amount_basis"])
                elif metric["percent"] is not None and Decimal(metric["percent"])>=90:
                    add("work_order",o,"claim_near_limit","warning",percent=metric["percent"])
            else:
                excluded_orders+=1
                add("work_order",o,"claim_incomparable","review")
            if o["status"]=="issued" and o["end_date"] is not None:
                days=(o["end_date"]-now.date()).days
                if days<0:
                    add("work_order",o,"po_past_end","high",days=days)
                elif days<=30:
                    add("work_order",o,"po_end_soon","warning",days=days)
            if o["scope_assessment"]=="undetermined":
                add("work_order",o,"scope_unreviewed","review")
            catalog=item_groups[o["id"]]
            catalog_complete=bool(catalog and catalog_reviews.get(o["id"])==catalog_fingerprint(catalog))
            if not catalog_complete:
                add("work_order",o,"catalog_incomplete","review",item_count=len(catalog))
            effective=[c for c in related if c["status"] in ("issued","approved")]
            missing=[]
            for c in effective:
                review=quantity_sets.get(c["id"])
                if not catalog or not review or not review["complete"] or review["line_count"]!=len(catalog):
                    missing.append(c["id"])
                    add("claim",c,"quantity_review_incomplete","review",item_count=len(catalog))
            exceeded=unknown_limits=0
            for item in catalog:
                if item["quantity"] is None or item["tolerance_percent"] is None:
                    unknown_limits+=1
                    continue
                allowed=item["quantity"]*(1+item["tolerance_percent"]/Decimal(100))
                if quantity_totals.get(item["id"],Decimal(0))>allowed:
                    exceeded+=1
            if exceeded:
                add("work_order",o,"quantity_overrun_known" if not missing else "quantity_overrun_partial","high" if not missing else "warning",item_count=exceeded,incomplete_claims=len(missing))
            if unknown_limits:
                add("work_order",o,"quantity_limit_unknown","review",item_count=unknown_limits)
        rank={"high":0,"warning":1,"review":2}
        alerts.sort(key=lambda a:(rank[a["severity"]],-a["evidence"].get("days",0) if a["code"]=="claim_overdue" else 0,a["entity"],a["id"],a["code"]))
        selected=[a for a in alerts if (severity=="all" or a["severity"]==severity) and (entity=="all" or a["entity"]==entity)]
        return {"as_of":now.isoformat(),"contract_count":len(contracts),"work_order_count":len(live_orders),"claim_count":len(live_claims),
            "alert_count":len(alerts),"severity_counts":dict(Counter(a["severity"] for a in alerts)),
            "affected_records":len({(a["entity"],a["id"]) for a in alerts}),
            "filtered_count":len(selected),"alerts":selected[offset:offset+limit],
            "pipeline":{"phases":[{"name":p,"count":phase_counts[p]} for p in PHASES],"untracked":untracked,
                "overdue":overdue,"follow_up_due":follow_up,"finished":finished},
            "claim_metrics":{"excluded_orders":excluded_orders,"groups":[{"currency":k[0],"amount_basis":k[1],
                "order_count":v["order_count"],"order_value":format(v["order_value"],"f"),
                "claim_value":format(v["claim_value"],"f"),"remaining_value":format(v["order_value"]-v["claim_value"],"f")} for k,v in sorted(groups.items())]},
            "portfolio":{k:v for k,v in portfolio.items() if k!="alerts"},"forecast_available":False}

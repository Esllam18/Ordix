"""Conditional billing-rate scenarios; never physical progress or cash forecasts."""
from collections import Counter, defaultdict
from datetime import date, timedelta
from decimal import Decimal, ROUND_CEILING, localcontext

from .claim_tracking import tracking_state
from .claim_workflow import STAGES

HORIZON=365


def history_window(today):
    end=today.replace(day=1)
    starts=[]
    cursor=end
    for _ in range(3):
        cursor=(cursor-timedelta(days=1)).replace(day=1)
        starts.append(cursor)
    return list(reversed(starts)),end


def scenario(limit, observations, today):
    """Observations are effective claim-date/value pairs, not actual work dates."""
    if limit is None:
        return {"state":"limit_unknown"}
    if any(d is None or d>today or v is None or v<0 for d,v in observations):
        return {"state":"history_incomplete"}
    with localcontext() as ctx:
        ctx.prec=80
        total=sum((v for _,v in observations),Decimal(0))
        remaining=limit-total
        common={"limit":format(limit,"f"),"consumed":format(total,"f"),"remaining":format(remaining,"f")}
        if remaining<=0:
            return {"state":"limit_reached",**common}
        starts,end=history_window(today)
        buckets=[sum((v for d,v in observations if start<=d<stop),Decimal(0))
                 for start,stop in zip(starts,starts[1:]+[end])]
        if any(v<=0 for v in buckets):
            return {"state":"insufficient_history",**common}
        days=(end-starts[0]).days
        rate=sum(buckets,Decimal(0))/days
        # Use exact totals for day rounding; displayed rate is not reused.
        needed=(remaining*days/sum(buckets,Decimal(0))).to_integral_value(rounding=ROUND_CEILING)
        return {"state":"scenario_available",**common,"window_start":starts[0].isoformat(),
                "window_end":(end-timedelta(days=1)).isoformat(),"window_days":days,
                "monthly":[{"month":d.strftime("%Y-%m"),"value":format(v,"f")} for d,v in zip(starts,buckets)],
                "daily_rate":format(rate.quantize(Decimal("0.0001")),"f"),
                "days_to_limit":int(needed) if needed<=HORIZON else None,
                "date_to_limit":(today+timedelta(days=int(needed))).isoformat() if needed<=HORIZON else None,
                "beyond_horizon":needed>HORIZON}


def overview(contracts,orders,claims,items,catalog_reviews,sets,lines,now):
    from .contract_quantity_allocation import catalog_fingerprint
    today=now.date()
    active={x["id"] for x in contracts if x["status"]=="active"}
    eligible={x["id"]:x for x in orders if x["status"]=="issued" and x["contract_id"] in active}
    noncancelled={x["id"] for x in contracts if x["status"]!="cancelled"}
    tracked_orders={x["id"] for x in orders if x["status"]!="cancelled" and x["contract_id"] in noncancelled}
    by_order=defaultdict(list)
    catalog=defaultdict(list)
    by_claim=defaultdict(dict)
    for c in claims:
        if c["status"] in ("issued","approved"):
            by_order[c["work_order_id"]].append(c)
    for i in items:
        catalog[i["work_order_id"]].append(i)
    for l in lines:
        by_claim[l["claim_id"]][l["po_item_id"]]=l["quantity"]
    financial=[]
    quantities=[]
    fs=Counter()
    qs=Counter()
    def retain(rows,counters,record,result):
        counters[result["state"]]+=1
        if result["state"] in ("scenario_available","limit_reached"):
            rows.append({**record,**result})
    for oid,o in eligible.items():
        history=by_order[oid]
        key={"before_tax":"net_value","including_tax":"gross_value"}.get(o["amount_basis"])
        result=scenario(o["current_value"],[(c["claim_date"],c[key]) for c in history],today) if key and all(c["currency"]==o["currency"] for c in history) else {"state":"basis_unknown"}
        retain(financial,fs,{"work_order_id":oid,"number":o["number"],"contract_id":o["contract_id"],
                             "currency":o["currency"],"amount_basis":o["amount_basis"]},result)
        rows=catalog[oid]
        ids={i["id"] for i in rows}
        covered=bool(ids and catalog_reviews.get(oid)==catalog_fingerprint(rows)
            and all(sets.get(c["id"],False) and set(by_claim[c["id"]])==ids for c in history))
        if not rows:
            qs["catalog_missing"]+=1
        for i in rows:
            if not covered:
                result={"state":"coverage_incomplete"}
            elif i["quantity"] is None or i["tolerance_percent"] is None:
                result={"state":"limit_unknown"}
            else:
                with localcontext() as ctx:
                    ctx.prec=80
                    limit=i["quantity"]*(1+i["tolerance_percent"]/Decimal(100))
                result=scenario(limit,[(c["claim_date"],by_claim[c["id"]][i["id"]]) for c in history],today)
            retain(quantities,qs,{"work_order_id":oid,"number":o["number"],"item_id":i["id"],"code":i["code"],"unit":i["unit"]},result)
    stages={s["id"]:{"stage_id":s["id"],"name":s["name_ar"],"target_days":s["sla_days"],"open_count":0,"overdue_count":0,"longest_days":None} for s in STAGES}
    for c in claims:
        if c["status"]=="cancelled" or c["work_order_id"] not in tracked_orders:
            continue
        track=tracking_state(c,now)
        if track["stage"] is None or track["completed"]:
            continue
        s=stages[track["stage"]["id"]]
        s["open_count"]+=1
        s["overdue_count"]+=int(track["overdue"])
        d=track["elapsed_days"]
        if d is not None:
            s["longest_days"]=max(d,s["longest_days"] or 0)
    def rank(r):
        return (0 if r["state"]=="limit_reached" else 1,r.get("days_to_limit") if r.get("days_to_limit") is not None else HORIZON+1,r["work_order_id"],r.get("item_id",""))
    return {"as_of":now.isoformat(),"eligible_order_count":len(eligible),"horizon_days":HORIZON,
            "financial_counts":dict(fs),"quantity_counts":dict(qs),"financial_result_count":len(financial),"quantity_result_count":len(quantities),
            "financial":sorted(financial,key=rank)[:20],"quantities":sorted(quantities,key=rank)[:20],
            "stages":sorted(stages.values(),key=lambda s:(-s["overdue_count"],-s["open_count"],s["stage_id"])),
            "method":"three_complete_months_positive_claim_date_rate","conditional_only":True}

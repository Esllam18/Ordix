from decimal import Decimal

COMMITTED = ("issued", "completed")


def allocation(contract, orders):
    included = [o for o in orders if o["status"] in COMMITTED]
    comparable = contract["amount_basis"] != "unknown" and all(
        o["currency"] == contract["currency"] and o["amount_basis"] == contract["amount_basis"] for o in included)
    total = sum((o["current_value"] for o in included), Decimal(0)) if comparable else None
    value = contract["contract_value"]
    percent = total / value * 100 if total is not None and value > 0 else None
    def fmt(x):
        return None if x is None else format(x, "f")
    return {
        "currency": contract["currency"], "amount_basis": contract["amount_basis"],
        "committed_value": fmt(total), "remaining_value": fmt(value-total if total is not None else None),
        "allocated_percent": fmt(percent.quantize(Decimal("0.01")) if percent is not None else None),
        "included_count": len(included), "draft_count": sum(o["status"]=="draft" for o in orders),
        "cancelled_count": sum(o["status"]=="cancelled" for o in orders),
        "order_count": len(orders), "comparable": comparable,
        "overrun": None if total is None else total>value,
    }


def next_status(current, target):
    # Issued cancellation requires later claim reconciliation; do not release committed value blindly.
    return (current,target) in {("draft","issued"),("draft","cancelled"),("issued","completed")}


def adjusted_value(current, direction, amount):
    if direction not in ("increase","decrease") or amount<=0:
        raise ValueError("Invalid adjustment")
    result=current+amount if direction=="increase" else current-amount
    if not Decimal(0)<=result<Decimal("10000000000000000"):
        raise ValueError("Adjustment outside supported amount range")
    return result

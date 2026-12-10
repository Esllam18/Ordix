"""Exact arithmetic for a reviewed PO item. No entitlement or automatic posting."""
from decimal import Decimal


def analyze_item(authorized_qty, tolerance_percent, previous_qty, current_qty, unit_rate):
    values=(authorized_qty,tolerance_percent,previous_qty,current_qty,unit_rate)
    if any(v is not None and (not isinstance(v,Decimal) or not v.is_finite() or v<0) for v in values):
        raise ValueError("Nonnegative finite decimal inputs required")
    def fmt(v):
        return None if v is None else format(v,"f")
    allowed=None if authorized_qty is None or tolerance_percent is None else authorized_qty*(1+tolerance_percent/Decimal(100))
    cumulative=None if previous_qty is None or current_qty is None else previous_qty+current_qty
    prior=None if allowed is None or previous_qty is None else max(Decimal(0),previous_qty-allowed)
    excess=None if allowed is None or cumulative is None else max(Decimal(0),cumulative-allowed)
    incremental=None if prior is None or excess is None else excess-prior
    return {"authorized_qty":fmt(authorized_qty),"tolerance_percent":fmt(tolerance_percent),
            "allowed_qty":fmt(allowed),"previous_qty":fmt(previous_qty),"current_qty":fmt(current_qty),
            "cumulative_qty":fmt(cumulative),"previous_excess":fmt(prior),"cumulative_excess":fmt(excess),
            "incremental_excess":fmt(incremental),"unit_rate":fmt(unit_rate),
            "incremental_exposure":fmt(None if incremental is None or unit_rate is None else incremental*unit_rate),
            "cumulative_exposure":fmt(None if excess is None or unit_rate is None else excess*unit_rate)}

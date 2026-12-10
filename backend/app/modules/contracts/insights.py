from datetime import date
from decimal import Decimal


def contract_insights(row, adjustments, today: date):
    """Use only stored facts. Missing original value and unknown basis stay unknown."""
    original = row.get("original_value")
    current = row["contract_value"]
    increases = sum((a["amount"] for a in adjustments if a["direction"] == "increase"), Decimal(0))
    decreases = sum((a["amount"] for a in adjustments if a["direction"] == "decrease"), Decimal(0))
    opening_difference = None if original is None else current - increases + decreases - original
    alerts = []
    def alert(code, severity, **evidence):
        alerts.append(dict(code=code, severity=severity, evidence=evidence))
    if original is None:
        alert("original_unknown", "review")
    elif opening_difference != 0:
        alert("opening_difference", "review", amount=format(opening_difference, "f"))
    if row.get("amount_basis") == "unknown":
        alert("basis_unknown", "review")
    if not row.get("document_id"):
        alert("contract_document_missing", "review")
    if not row.get("boq_document_id"):
        alert("boq_missing", "review")
    end = row.get("end_date")
    days = (end - today).days if end else None
    if row.get("status") == "active":
        if days is None:
            alert("end_unknown", "review")
        elif days < 0:
            alert("past_end", "high", days=days)
        elif days <= 30:
            alert("end_soon", "warning", days=days)
    return {
        "as_of": today.isoformat(),
        "original_value": None if original is None else format(original, "f"),
        "current_value": format(current, "f"),
        "recorded_increases": format(increases, "f"),
        "recorded_decreases": format(decreases, "f"),
        "adjustment_count": len(adjustments),
        "opening_difference": None if opening_difference is None else format(opening_difference, "f"),
        "days_to_end": days,
        "alerts": alerts,
        "po_metrics": None,
        "claim_metrics": None,
    }

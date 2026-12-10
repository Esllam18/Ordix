from decimal import Decimal as D
from datetime import date
from types import SimpleNamespace
import pytest
from app.modules.contracts.allowance_math import reconcile, header_fingerprint

DAY=date(2026,12,10)
CLAIM=dict(currency="EGP",net_value=D("1050"),period_start=date(2026,12,1),period_end=DAY)
ORDER=dict(id="p",contract_id="c",scope_assessment="outside")
RULE=dict(id="r",kind="outside_scope",contract_id="c",work_order_id=None,percent=D(5),effective_from=date(2026,1,1),effective_to=None,reference="REF",document_id="doc",document_version=1)


def entry(base="1000",day=DAY):
    return SimpleNamespace(eligible_base=D(base),effective_date=day,basis_evidence="Reviewed")


def test_reconcile_already_included_allowance():
    r=reconcile(CLAIM,ORDER,D(1000),D(0),[(RULE,entry())])
    assert r["balanced"] and D(r["allowance_total"])==50
    assert not r["changes_financial_totals"]


def test_distinct_bases_and_no_duplicate_type():
    inflation={**RULE,"id":"i","kind":"inflation","percent":D(10),"work_order_id":"p"}
    r=reconcile({**CLAIM,"net_value":D(1090)},ORDER,D(1000),D(0),[(RULE,entry("800")),(inflation,entry("500"))])
    assert r["balanced"] and D(r["allowance_total"])==90
    with pytest.raises(ValueError):
        reconcile(CLAIM,ORDER,D(1000),D(0),[(RULE,entry()),({**RULE,"id":"other","work_order_id":"p"},entry())])


def test_scope_context_and_date():
    for claim,order,rule,e in [
        (CLAIM,{**ORDER,"scope_assessment":"undetermined"},RULE,entry()),
        (CLAIM,ORDER,{**RULE,"work_order_id":"foreign"},entry()),
        (CLAIM,ORDER,RULE,entry(day=date(2026,11,30))),
        (CLAIM,ORDER,{**RULE,"effective_to":date(2026,12,9)},entry()),
        ({**CLAIM,"period_start":None},ORDER,RULE,entry()),
        (CLAIM,ORDER,RULE,entry("1001"))]:
        with pytest.raises(ValueError):
            reconcile(claim,order,D(1000),D(0),[(rule,e)])


def test_unknown_net_and_unbalanced_values():
    with pytest.raises(ValueError):
        reconcile({**CLAIM,"net_value":None},ORDER,D(1000),D(0),[])
    r=reconcile(CLAIM,ORDER,D(1000),D(0),[])
    assert not r["balanced"] and D(r["difference"])==50


def test_rounding_and_header_fingerprint():
    r=reconcile({**CLAIM,"net_value":D("1.0001")},ORDER,D(1),D(0),[({**RULE,"percent":D("0.005")},entry("1"))])
    assert r["balanced"] and D(r["allowance_total"])==D("0.0001")
    assert header_fingerprint(CLAIM)!=header_fingerprint({**CLAIM,"net_value":D(1000)})
    assert header_fingerprint(CLAIM)==header_fingerprint({**CLAIM,"revision":42})

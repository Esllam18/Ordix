from uuid import uuid4
from hashlib import sha256
from hmac import compare_digest
from decimal import Decimal
import json
from sqlalchemy import text,bindparam,JSON
from app.modules.organizations.team_domain import TeamConflict,TeamMissing
from .claim_repository import ClaimRepository
from .allowance_math import header_fingerprint,reconcile


class AllowanceRepository(ClaimRepository):
    @staticmethod
    def _json(row):
        return {k:format(v,"f") if isinstance(v,Decimal) else v for k,v in row.items()}

    def _context(self,c,org,kind,rid):
        if kind=="contract":
            return self._contract(c,org,rid),None
        if kind=="work-order":
            order=self._order(c,org,rid)
            return self._contract(c,org,order["contract_id"]),order
        raise TeamMissing()

    def _rules(self,c,org,cid,oid):
        return [dict(r) for r in c.execute(text("SELECT r.*,d.filename AS document_name FROM allowance_rules r JOIN document_versions d ON d.organization_id=r.organization_id AND d.document_id=r.document_id AND d.number=r.document_version WHERE r.organization_id=:org AND r.contract_id=:cid AND (r.work_order_id IS NULL OR r.work_order_id=:oid) ORDER BY r.kind,r.effective_from DESC,r.id"),{"org":org,"cid":cid,"oid":oid}).mappings()]

    def rules(self,actor,org,kind,rid):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            contract,order=self._context(c,org,kind,rid)
            return [self._json(r) for r in self._rules(c,org,contract["id"],order["id"] if order else None)]

    def add_rule(self,actor,org,kind,rid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            contract,order=self._context(c,org,kind,rid)
            if contract["status"]=="cancelled" or (order and order["status"]=="cancelled"):
                raise TeamConflict()
            oid=order["id"] if order else None
            for r in self._rules(c,org,contract["id"],oid):
                if r["work_order_id"]==oid and r["kind"]==body.kind and (r["effective_to"] is None or r["effective_to"]>=body.effective_from) and (body.effective_to is None or body.effective_to>=r["effective_from"]):
                    raise TeamConflict()
            version=self._document_version(c,org,body.document_id)
            vals=body.model_dump()
            vals.update(organization_id=org,id=str(uuid4()),contract_id=contract["id"],work_order_id=oid,
                document_id=str(body.document_id),document_version=version,actor_id=actor)
            row=c.execute(text("INSERT INTO allowance_rules ("+",".join(vals)+") VALUES ("+",".join(":"+k for k in vals)+") RETURNING *"),vals).mappings().one()
            self._event(c,actor,org,row["id"],"allowance.rule_recorded")
            return self._json(row)

    def _state(self,c,org,cid):
        claim=self._get_claim(c,org,cid)
        order=self._order(c,org,claim["work_order_id"])
        rules=self._rules(c,org,order["contract_id"],order["id"])
        latest=c.execute(text("SELECT * FROM claim_allowance_reviews WHERE organization_id=:org AND claim_id=:id ORDER BY revision DESC LIMIT 1"),{"org":org,"id":cid}).mappings().one_or_none()
        return claim,order,rules,latest

    def claim_review(self,actor,org,cid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            claim,order,rules,latest=self._state(c,org,cid)
            return {"revision":claim["revision"],"status":claim["status"],"currency":claim["currency"],"net_value":None if claim["net_value"] is None else format(claim["net_value"],"f"),
                "period_start":claim["period_start"],"period_end":claim["period_end"],"scope_assessment":order["scope_assessment"],
                "rules":[self._json(r) for r in rules],"latest_review":self._json(latest) if latest else None,
                "review_current":bool(latest and latest["claim_fingerprint"]==header_fingerprint(claim)
                    and latest["snapshot"]["scope_assessment"]==order["scope_assessment"] and claim["status"]!="cancelled")}

    def _plan_allowance(self,c,org,cid,body):
        claim,order,rules,_=self._state(c,org,cid)
        if claim["revision"]!=body.expected_revision or claim["status"]=="cancelled" or order["status"]=="cancelled":
            raise TeamConflict()
        lookup={r["id"]:r for r in rules}
        try:
            report=reconcile(claim,order,body.base_work,body.other_adjustments,[(lookup[str(e.rule_id)],e) for e in body.entries])
        except (ValueError,KeyError):
            raise TeamConflict() from None
        version=self._document_version(c,org,body.document_id)
        report.update(scope_assessment=order["scope_assessment"],other_adjustments_reason=body.other_adjustments_reason)
        fingerprint=header_fingerprint(claim)
        report["review_token"]=sha256(json.dumps({"org":org,"id":cid,"fingerprint":fingerprint,"body":body.model_dump(mode="json",exclude={"review_token"}),"version":version,"report":report},sort_keys=True).encode()).hexdigest()
        return claim,version,fingerprint,report

    def preview_allowance(self,actor,org,cid,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.manage")
            return self._plan_allowance(c,org,cid,body)[3]

    def save_allowance(self,actor,org,cid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            claim,version,fingerprint,report=self._plan_allowance(c,org,cid,body)
            if not report["balanced"] or not body.review_token or not compare_digest(body.review_token,report["review_token"]):
                raise TeamConflict()
            c.execute(text("INSERT INTO claim_allowance_reviews (organization_id,claim_id,revision,claim_fingerprint,base_work,other_adjustments,document_id,document_version,reason,snapshot,actor_id) VALUES (:org,:id,:rev,:fingerprint,:base,:other,:doc,:version,:reason,:snapshot,:actor)").bindparams(bindparam("snapshot",type_=JSON)),
                {"org":org,"id":cid,"rev":claim["revision"]+1,"fingerprint":fingerprint,"base":body.base_work,"other":body.other_adjustments,"doc":str(body.document_id),"version":version,"reason":body.reason,"snapshot":report,"actor":actor})
            self._change_claim(c,actor,org,claim,"allowance_review",body.reason,{},str(body.document_id),version)
            return {"revision":claim["revision"]+1,"review":report}

from uuid import uuid4
from datetime import datetime
from zoneinfo import ZoneInfo
import json
from hashlib import sha256
from hmac import compare_digest
from sqlalchemy import text, bindparam, JSON
from sqlalchemy.exc import IntegrityError
from app.modules.organizations.team_domain import TeamMissing, TeamConflict
from .repository import ContractRepository
from .work_order_domain import number_key, WorkOrderInput
from .allocation import allocation, next_status, adjusted_value
from .claim_insights import claim_balance
from .work_order_insights import review_order


class WorkOrderRepository(ContractRepository):
    @staticmethod
    def _row(r):
        return {**r,**{k:format(r[k],"f") for k in ("original_value","current_value") if r.get(k) is not None}}

    def _contract(self,c,org,cid):
        r=c.execute(text("SELECT * FROM contracts WHERE organization_id=:org AND id=:id"),{"org":org,"id":cid}).mappings().one_or_none()
        if r is None:
            raise TeamMissing()
        return r

    def _review(self,c,org,body,exclude_id=None):
        cid=str(body.contract_id)
        contract=self._contract(c,org,cid)
        scope=str(body.scope_id or contract["scope_id"])
        area=str(body.area_id) if body.area_id else None
        for sid in {scope,area}-{None}:
            if not c.execute(text("SELECT id FROM organization_scopes WHERE organization_id=:org AND id=:id AND active=true"),{"org":org,"id":sid}).scalar_one_or_none():
                raise TeamMissing()
        if area==scope:
            raise TeamConflict()
        linked=not area or bool(c.execute(text("SELECT 1 FROM scope_area_links WHERE organization_id=:org AND scope_id=:scope AND area_id=:area"),{"org":org,"scope":scope,"area":area}).scalar_one_or_none())
        coverage={contract["scope_id"],*(r["id"] for r in self._coverage(c,org,cid))}
        orders=c.execute(text("SELECT status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org AND contract_id=:id AND (CAST(:exclude AS VARCHAR) IS NULL OR id<>:exclude)"),{"org":org,"id":cid,"exclude":exclude_id}).mappings().all()
        report=review_order(contract,orders,body,coverage,linked)
        duplicate=c.execute(text("SELECT 1 FROM work_orders WHERE organization_id=:org AND contract_id=:id AND number_key=:key AND (CAST(:exclude AS VARCHAR) IS NULL OR id<>:exclude)"),{"org":org,"id":cid,"key":number_key(body.number),"exclude":exclude_id}).scalar_one_or_none()
        report["duplicate"]=bool(duplicate)
        return contract,scope,area,report

    def _creation_plan(self,c,org,body):
        contract,scope,area,report=self._review(c,org,body)
        doc=self._document_version(c,org,body.document_id) if body.document_id else None
        boq=self._document_version(c,org,body.boq_document_id,xlsx=True) if body.boq_document_id else None
        report["can_save"]=contract["status"]!="cancelled" and (
            body.status!="issued" or (doc is not None and body.issue_date is not None and body.issue_date<=self._today()))
        report["review_token"]=sha256(json.dumps({"org":org,"body":body.model_dump(mode="json",exclude={"review_token","review_reason"}),
            "scope":scope,"area":area,"report":report,"document_version":doc,"boq_version":boq,
            "contract_revision":contract["metadata_revision"],"contract_status":contract["status"]},sort_keys=True).encode()).hexdigest()
        return contract,scope,area,doc,boq,report

    def preview(self,actor,org,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            return self._creation_plan(c,org,body)[-1]

    def create_order(self,actor,org,body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                contract,scope,area,doc,boq,report=self._creation_plan(c,org,body)
                if (not report["can_save"] or report["duplicate"] or not body.review_token or
                    not compare_digest(body.review_token,report["review_token"]) or
                    (body.status=="issued" and report["requires_review"] and not body.review_reason)):
                    raise TeamConflict()
                oid=str(uuid4())
                values=body.model_dump(exclude={"contract_id","scope_id","area_id","document_id","boq_document_id","review_token"})
                values.update(organization_id=org,id=oid,contract_id=str(body.contract_id),scope_id=scope,area_id=area,
                    number_key=number_key(body.number),currency=contract["currency"],amount_basis=contract["amount_basis"],
                    document_id=str(body.document_id) if body.document_id else None,document_version=doc,
                    boq_document_id=str(body.boq_document_id) if body.boq_document_id else None,boq_document_version=boq,
                    review_snapshot=report,created_by=actor)
                # Column names are exclusively validated model fields and server constants.
                cols=",".join(values)
                binds=",".join(":"+k for k in values)
                r=c.execute(text(f"INSERT INTO work_orders ({cols}) VALUES ({binds}) RETURNING *")
                    .bindparams(bindparam("review_snapshot",type_=JSON)),values).mappings().one()
                self._event(c,actor,org,oid,"work_order.created")
                return self._row(r)
        except IntegrityError:
            raise TeamConflict() from None

    def orders(self,actor,org,contract_id=None,query="",offset=0,limit=50):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            rows=c.execute(text(
                "SELECT w.*,t.contract_number,t.name AS contract_name,t.scope_id AS contract_scope_id,t.client_name,t.sector,"
                "s.name_ar AS scope_ar,s.name_en AS scope_en,a.name_ar AS area_ar,a.name_en AS area_en "
                "FROM work_orders w JOIN contracts t ON t.organization_id=w.organization_id AND t.id=w.contract_id "
                "JOIN organization_scopes s ON s.organization_id=w.organization_id AND s.id=w.scope_id "
                "LEFT JOIN organization_scopes a ON a.organization_id=w.organization_id AND a.id=w.area_id "
                "WHERE w.organization_id=:org AND (CAST(:cid AS VARCHAR) IS NULL OR w.contract_id=:cid) "
                "AND (strpos(lower(w.number),lower(:q))>0 OR strpos(lower(w.title),lower(:q))>0 OR strpos(lower(t.contract_number),lower(:q))>0 OR :q='') "
                "ORDER BY w.created_at DESC,w.id DESC LIMIT :limit OFFSET :offset"
            ),{"org":org,"cid":contract_id,"q":query,"offset":offset,"limit":limit}).mappings()
            return [self._row(r) for r in rows]


    @staticmethod
    def _today():
        return datetime.now(ZoneInfo("Africa/Cairo")).date()

    def _order(self,c,org,oid):
        row=c.execute(text(
            "SELECT w.*,t.contract_number,t.name AS contract_name,t.client_name,t.sector,s.name_ar AS scope_ar,s.name_en AS scope_en,"
            "a.name_ar AS area_ar,a.name_en AS area_en,d.filename AS document_name,b.filename AS boq_name "
            "FROM work_orders w JOIN contracts t ON t.organization_id=w.organization_id AND t.id=w.contract_id "
            "JOIN organization_scopes s ON s.organization_id=w.organization_id AND s.id=w.scope_id "
            "LEFT JOIN organization_scopes a ON a.organization_id=w.organization_id AND a.id=w.area_id "
            "LEFT JOIN document_versions d ON d.organization_id=w.organization_id AND d.document_id=w.document_id AND d.number=w.document_version "
            "LEFT JOIN document_versions b ON b.organization_id=w.organization_id AND b.document_id=w.boq_document_id AND b.number=w.boq_document_version "
            "WHERE w.organization_id=:org AND w.id=:id"),{"org":org,"id":oid}).mappings().one_or_none()
        if row is None:
            raise TeamMissing()
        return row

    def _order_detail(self,c,org,oid):
        row=self._order(c,org,oid)
        contract=self._contract(c,org,row["contract_id"])
        orders=c.execute(text("SELECT status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org AND contract_id=:id"),{"org":org,"id":row["contract_id"]}).mappings().all()
        history=[dict(h) for h in c.execute(text(
            "SELECT e.*,d.filename AS document_name FROM work_order_events e LEFT JOIN document_versions d ON d.organization_id=e.organization_id AND d.document_id=e.document_id AND d.number=e.document_version "
            "WHERE e.organization_id=:org AND e.work_order_id=:id ORDER BY e.revision DESC"),{"org":org,"id":oid}).mappings()]
        from decimal import Decimal
        increases=sum((h["amount"] for h in history if h["kind"]=="increase"),Decimal(0))
        decreases=sum((h["amount"] for h in history if h["kind"]=="decrease"),Decimal(0))
        difference=None if row["original_value"] is None else row["current_value"]-row["original_value"]-increases+decreases
        claims=c.execute(text("SELECT status,currency,net_value,gross_value FROM claims WHERE organization_id=:org AND work_order_id=:id"),{"org":org,"id":oid}).mappings().all()
        return {"order":self._row(row),"allocation":allocation(contract,orders),
                "adjustments":{"increases":format(increases,"f"),"decreases":format(decreases,"f"),
                "count":sum(h["kind"]!="status" for h in history),"opening_difference":None if difference is None else format(difference,"f")},
                "history":[{**h,"amount":None if h["amount"] is None else format(h["amount"],"f")} for h in history],
                "as_of":self._today().isoformat(),"claim_metrics":claim_balance(row,claims)}

    def order_detail(self,actor,org,oid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            return self._order_detail(c,org,oid)

    def _record_change(self,c,actor,org,row,body,kind,changes,doc=None,version=None,review=None):
        oid=row["id"]
        revision=row["revision"]+1
        before={k:row[k] for k in changes}
        after={**changes,"review":review}
        vals={**changes,"revision":revision,"org":org,"id":oid}
        sets=",".join(f"{k}=:{k}" for k in changes)
        c.execute(text(f"UPDATE work_orders SET {sets},revision=:revision WHERE organization_id=:org AND id=:id"),vals)
        params=dict(org=org,id=oid,revision=revision,kind=kind,reference=getattr(body,"reference",None),reason=body.reason,
                    date=body.effective_date,amount=getattr(body,"amount",None),doc=doc,version=version,actor=actor,
                    before=json.loads(json.dumps(before,default=str)),after=json.loads(json.dumps(after,default=str)))
        c.execute(text("INSERT INTO work_order_events (organization_id,work_order_id,revision,kind,reference,reason,effective_date,amount,document_id,document_version,actor_id,before,after) "
                       "VALUES (:org,:id,:revision,:kind,:reference,:reason,:date,:amount,:doc,:version,:actor,:before,:after)")
                  .bindparams(bindparam("before",type_=JSON),bindparam("after",type_=JSON)),params)
        self._event(c,actor,org,oid,"work_order."+kind)
        return self._order_detail(c,org,oid)

    def _change_plan(self,c,org,oid,body,operation):
        row=self._order(c,org,oid)
        if row["revision"]!=body.expected_revision or body.effective_date>self._today():
            raise TeamConflict()
        contract=self._contract(c,org,row["contract_id"])
        if contract["status"]=="cancelled" and not (operation=="status" and body.target=="cancelled"):
            raise TeamConflict()
        doc=str(body.document_id) if body.document_id else None
        version=self._document_version(c,org,body.document_id) if doc else None
        issue_review=None
        if operation=="adjustment":
            if row["status"]!="issued" or row["amount_basis"]=="unknown" or (row["issue_date"] and body.effective_date<row["issue_date"]):
                raise TeamConflict()
            if (row["currency"],row["amount_basis"])!=(contract["currency"],contract["amount_basis"]):
                raise TeamConflict()
            try:
                value=adjusted_value(row["current_value"],body.direction,body.amount)
            except ValueError:
                raise TeamConflict() from None
            changes={"current_value":value}
            kind=body.direction
        else:
            if not next_status(row["status"],body.target) or (row["issue_date"] and body.effective_date<row["issue_date"] and body.target=="completed"):
                raise TeamConflict()
            if body.target=="cancelled" and c.execute(text("SELECT 1 FROM claims WHERE organization_id=:org AND work_order_id=:oid AND status<>\'cancelled\' LIMIT 1"),{"org":org,"oid":oid}).scalar_one_or_none():
                raise TeamConflict()
            kind="status"
            changes={"status":body.target}
            if body.target=="issued":
                if doc is None:
                    raise TeamConflict()
                raw={k:row[k] for k in WorkOrderInput.model_fields if k in row}
                raw.update(status="issued",issue_date=body.effective_date,document_id=doc,review_reason=body.reason)
                model=WorkOrderInput.model_validate(raw)
                _,_,_,issue_review=self._review(c,org,model,exclude_id=oid)
                if issue_review["duplicate"] or (row["currency"],row["amount_basis"])!=(contract["currency"],contract["amount_basis"]):
                    raise TeamConflict()
                changes.update(issue_date=body.effective_date,document_id=doc,document_version=version)
        others=[dict(o) for o in c.execute(text("SELECT id,status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org AND contract_id=:id AND id<>:oid"),{"org":org,"id":row["contract_id"],"oid":oid}).mappings()]
        before=allocation(contract,[*others,row])
        after=allocation(contract,[*others,{**row,**changes}])
        report={"operation":operation,"kind":kind,"before":before,"after":after,
                "order_value_before":format(row["current_value"],"f"),
                "order_value_after":format(changes.get("current_value",row["current_value"]),"f"),
                "status_before":row["status"],"status_after":changes.get("status",row["status"]),
                "issue_review":issue_review}
        # Optimistic confirmation of the exact review, repeated under organization lock.
        token=sha256(json.dumps({"body":body.model_dump(mode="json",exclude={"review_token"}),
            "order":oid,"org":org,"report":report,"document_version":version,
            "contract_revision":contract["metadata_revision"],"contract_status":contract["status"],
            "contract_value":format(contract["contract_value"],"f")},sort_keys=True).encode()).hexdigest()
        report["review_token"]=token
        return row,kind,changes,doc,version,report

    def preview_change(self,actor,org,oid,body,operation):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.manage")
            return self._change_plan(c,org,oid,body,operation)[-1]

    def apply_change(self,actor,org,oid,body,operation):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                row,kind,changes,doc,version,report=self._change_plan(c,org,oid,body,operation)
                if not body.review_token or not compare_digest(body.review_token,report["review_token"]):
                    raise TeamConflict()
                return self._record_change(c,actor,org,row,body,kind,changes,doc,version,report)
        except IntegrityError:
            raise TeamConflict() from None

    def adjust_order(self,actor,org,oid,body):
        return self.apply_change(actor,org,oid,body,"adjustment")

    def transition_order(self,actor,org,oid,body):
        return self.apply_change(actor,org,oid,body,"status")

from uuid import uuid4
from hashlib import sha256
from hmac import compare_digest
import json
from sqlalchemy import text,bindparam,JSON
from sqlalchemy.exc import IntegrityError
from app.modules.organizations.team_domain import TeamConflict,TeamMissing
from .work_order_repository import WorkOrderRepository
from .work_order_domain import number_key
from .claim_insights import review_claim,money


class ClaimRepository(WorkOrderRepository):
    @staticmethod
    def _claim_row(row):
        return {**row,**{k:money(row[k]) for k in ("net_value","tax_value","gross_value")}}

    def _plan(self,c,org,body):
        oid=str(body.work_order_id)
        order=self._order(c,org,oid)
        claims=c.execute(text("SELECT status,currency,net_value,gross_value FROM claims WHERE organization_id=:org AND work_order_id=:id"),{"org":org,"id":oid}).mappings().all()
        report=review_claim(order,claims,body,self._today())
        report["duplicate"]=bool(c.execute(text("SELECT 1 FROM claims WHERE organization_id=:org AND work_order_id=:id AND number_key=:key"),{"org":org,"id":oid,"key":number_key(body.number)}).scalar_one_or_none())
        version=self._document_version(c,org,body.document_id) if body.document_id else None
        report["can_issue"]=order["status"] in ("issued","completed") and body.claim_date<=self._today()
        report["review_token"]=sha256(json.dumps({"org":org,"body":body.model_dump(mode="json",exclude={"review_token","review_reason"}),"report":report,"po_revision":order["revision"],"document_version":version},sort_keys=True).encode()).hexdigest()
        return order,version,report

    def preview_claim(self,actor,org,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.manage")
            return self._plan(c,org,body)[2]

    def create_claim(self,actor,org,body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                order,version,report=self._plan(c,org,body)
                if report["duplicate"] or not body.review_token or not compare_digest(body.review_token,report["review_token"]):
                    raise TeamConflict()
                if order["status"]=="cancelled" or (body.status=="issued" and (not report["can_issue"] or (report["requires_review"] and not body.review_reason))):
                    raise TeamConflict()
                cid=str(uuid4())
                values=body.model_dump(exclude={"work_order_id","document_id","review_token"})
                values.update(organization_id=org,id=cid,work_order_id=str(body.work_order_id),number_key=number_key(body.number),
                    currency=order["currency"],document_id=str(body.document_id) if body.document_id else None,document_version=version,
                    review_snapshot=report,created_by=actor)
                cols=",".join(values)
                binds=",".join(":"+k for k in values)
                row=c.execute(text(f"INSERT INTO claims ({cols}) VALUES ({binds}) RETURNING *").bindparams(bindparam("review_snapshot",type_=JSON)),values).mappings().one()
                self._event(c,actor,org,cid,"claim.created")
                return self._claim_row(row)
        except IntegrityError:
            raise TeamConflict() from None

    def claims(self,actor,org,oid=None,query="",offset=0,limit=50,cid=None):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            rows=c.execute(text(
                "SELECT x.*,w.number AS po_number,w.title AS po_title,w.project,w.site,w.governorate,w.contract_id,w.scope_id,w.area_id,"
                "t.contract_number,t.name AS contract_name,t.client_name,s.name_ar AS scope_ar,a.name_ar AS area_ar,d.filename AS document_name "
                "FROM claims x JOIN work_orders w ON w.organization_id=x.organization_id AND w.id=x.work_order_id "
                "JOIN contracts t ON t.organization_id=w.organization_id AND t.id=w.contract_id "
                "JOIN organization_scopes s ON s.organization_id=w.organization_id AND s.id=w.scope_id "
                "LEFT JOIN organization_scopes a ON a.organization_id=w.organization_id AND a.id=w.area_id "
                "LEFT JOIN document_versions d ON d.organization_id=x.organization_id AND d.document_id=x.document_id AND d.number=x.document_version "
                "WHERE x.organization_id=:org AND (CAST(:oid AS VARCHAR) IS NULL OR x.work_order_id=:oid) "
                "AND (CAST(:cid AS VARCHAR) IS NULL OR w.contract_id=:cid) "
                "AND (:q='' OR strpos(lower(x.number),lower(:q))>0 OR strpos(lower(w.number),lower(:q))>0 OR strpos(lower(t.contract_number),lower(:q))>0) "
                "ORDER BY x.claim_date DESC,x.id DESC LIMIT :limit OFFSET :offset"
            ),{"org":org,"oid":oid,"cid":cid,"q":query,"offset":offset,"limit":limit}).mappings()
            return [self._claim_row(r) for r in rows]


    def workflow_catalog(self,actor,org):
        from .claim_workflow import workflow_template
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            return workflow_template()


    def type_catalog(self,actor,org):
        from .claim_types import claim_types
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            return claim_types()

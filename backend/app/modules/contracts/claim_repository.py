from uuid import uuid4
from hashlib import sha256
from hmac import compare_digest
import json
from datetime import datetime
from zoneinfo import ZoneInfo
from .claim_workflow import VERSION, workflow_template
from .claim_tracking import tracking_state, transition, BY_ID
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

    def _plan(self,c,org,body,exclude_id=None):
        oid=str(body.work_order_id)
        order=self._order(c,org,oid)
        claims=c.execute(text("SELECT status,currency,net_value,gross_value FROM claims WHERE organization_id=:org AND work_order_id=:id AND (CAST(:exclude AS VARCHAR) IS NULL OR id<>:exclude)"),{"org":org,"id":oid,"exclude":exclude_id}).mappings().all()
        report=review_claim(order,claims,body,self._today())
        report["duplicate"]=bool(body.number and c.execute(text("SELECT 1 FROM claims WHERE organization_id=:org AND work_order_id=:id AND number_key=:key AND (CAST(:exclude AS VARCHAR) IS NULL OR id<>:exclude)"),{"org":org,"id":oid,"key":number_key(body.number),"exclude":exclude_id}).scalar_one_or_none())
        version=self._document_version(c,org,body.document_id) if body.document_id else None
        if exclude_id and body.document_id:
            existing=self._get_claim(c,org,exclude_id)
            if existing['document_id']==str(body.document_id):
                version=existing['document_version']
        parent=self._contract(c,org,order["contract_id"])
        report["can_save"]=parent["status"]!="cancelled" and order["status"]!="cancelled"
        report["can_issue"]=report["can_save"] and order["status"] in ("issued","completed") and body.claim_date is not None and body.claim_date<=self._today() and body.number is not None and body.gross_value is not None
        report["review_token"]=sha256(json.dumps({"org":org,"body":body.model_dump(mode="json",exclude={"review_token","review_reason"}),"report":report,"po_revision":order["revision"],"document_version":version,"exclude_id":exclude_id},sort_keys=True).encode()).hexdigest()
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
                if not report["can_save"] or (body.status=="issued" and (not report["can_issue"] or (report["requires_review"] and not body.review_reason))):
                    raise TeamConflict()
                cid=str(uuid4())
                values=body.model_dump(exclude={"work_order_id","document_id","review_token"})
                values.update(organization_id=org,id=cid,work_order_id=str(body.work_order_id),number_key=number_key(body.number) if body.number else None,
                    currency=order["currency"],document_id=str(body.document_id) if body.document_id else None,document_version=version,
                    review_snapshot=report,created_by=actor)
                if body.status=="draft":
                    values.update(workflow_version=VERSION,stage_id="under-execution",stage_entered_at=self._now())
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
                "ORDER BY x.claim_date DESC NULLS LAST,x.created_at DESC,x.id DESC LIMIT :limit OFFSET :offset"
            ),{"org":org,"oid":oid,"cid":cid,"q":query,"offset":offset,"limit":limit}).mappings()
            return [{**self._claim_row(r),"tracking":tracking_state(r,self._now())} for r in rows]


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


    @staticmethod
    def _now():
        return datetime.now(ZoneInfo("Africa/Cairo"))

    def _get_claim(self,c,org,cid):
        row=c.execute(text("SELECT * FROM claims WHERE organization_id=:org AND id=:id"),{"org":org,"id":cid}).mappings().one_or_none()
        if row is None:
            raise TeamMissing()
        return row

    def _detail_claim(self,c,org,cid):
        row=self._get_claim(c,org,cid)
        order=self._order(c,org,row["work_order_id"])
        history=[dict(h) for h in c.execute(text(
            "SELECT e.*,u.display_name AS actor_name,d.filename AS evidence_name FROM claim_events e "
            "LEFT JOIN identity_users u ON u.id=e.actor_id LEFT JOIN document_versions d ON d.organization_id=e.organization_id AND d.document_id=e.document_id AND d.number=e.document_version "
            "WHERE e.organization_id=:org AND e.claim_id=:id ORDER BY e.revision DESC LIMIT 100"),{"org":org,"id":cid}).mappings()]
        name=None
        if row["assignee_id"]:
            name=self._member(c,org,row["assignee_id"]).display_name
        return {"claim":self._claim_row(row),"order":self._row(order),"tracking":tracking_state(row,self._now()),"assignee_name":name,"history":history}

    def claim_detail(self,actor,org,cid):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            return self._detail_claim(c,org,cid)

    def _change_claim(self,c,actor,org,row,kind,reason,changes,doc=None,version=None):
        rev=row["revision"]+1
        before={k:row[k] for k in changes}
        sets=",".join(f"{k}=:{k}" for k in changes)
        query="UPDATE claims SET "+(sets+"," if sets else "")+"revision=:rev WHERE organization_id=:org AND id=:id"
        stmt=text(query)
        if "review_snapshot" in changes:
            stmt=stmt.bindparams(bindparam("review_snapshot",type_=JSON))
        c.execute(stmt,{**changes,"org":org,"id":row["id"],"rev":rev})
        c.execute(text("INSERT INTO claim_events (organization_id,claim_id,revision,kind,reason,document_id,document_version,before,after,actor_id) VALUES (:org,:id,:rev,:kind,:reason,:doc,:version,:before,:after,:actor)")
            .bindparams(bindparam("before",type_=JSON),bindparam("after",type_=JSON)),
            {"org":org,"id":row["id"],"rev":rev,"kind":kind,"reason":reason,"doc":doc,"version":version,
            "before":json.loads(json.dumps(before,default=str)),"after":json.loads(json.dumps(changes,default=str)),"actor":actor})
        self._event(c,actor,org,row["id"],"claim."+kind)
        return self._detail_claim(c,org,row["id"])

    def _draft_plan(self,c,org,cid,body):
        row=self._get_claim(c,org,cid)
        if row["status"]!="draft" or row["revision"]!=body.expected_revision or row["work_order_id"]!=str(body.work_order_id):
            raise TeamConflict()
        order,version,report=self._plan(c,org,body,cid)
        if not report["can_save"]:
            raise TeamConflict()
        return row,version,report

    def preview_draft(self,actor,org,cid,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.manage")
            return self._draft_plan(c,org,cid,body)[2]

    def update_draft(self,actor,org,cid,body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                row,version,report=self._draft_plan(c,org,cid,body)
                if report["duplicate"] or not body.review_token or not compare_digest(body.review_token,report["review_token"]):
                    raise TeamConflict()
                if body.status=="issued" and (not report["can_issue"] or (report["requires_review"] and not body.review_reason)):
                    raise TeamConflict()
                changes=body.model_dump(exclude={"work_order_id","document_id","review_token","expected_revision","reason"})
                changes.update(number_key=number_key(body.number) if body.number else None,document_id=str(body.document_id) if body.document_id else None,document_version=version,review_snapshot=report)
                return self._change_claim(c,actor,org,row,"draft_updated",body.reason,changes)
        except IntegrityError:
            raise TeamConflict() from None

    def update_tracking(self,actor,org,cid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            row=self._get_claim(c,org,cid)
            if row["revision"]!=body.expected_revision or row["status"]=="cancelled" or row["workflow_completed_at"] or (body.last_contact and body.last_contact>self._today()):
                raise TeamConflict()
            if body.assignee_id and not c.execute(text("SELECT 1 FROM organization_memberships m JOIN identity_users u ON u.id=m.user_id WHERE m.organization_id=:org AND m.user_id=:id AND m.active=true AND u.active=true"),{"org":org,"id":str(body.assignee_id)}).scalar_one_or_none():
                raise TeamMissing()
            changes=body.model_dump(exclude={"expected_revision","reason"})
            changes["assignee_id"]=str(body.assignee_id) if body.assignee_id else None
            return self._change_claim(c,actor,org,row,"tracking_updated",body.reason,changes)

    def workflow_action(self,actor,org,cid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            row=self._get_claim(c,org,cid)
            if row["revision"]!=body.expected_revision:
                raise TeamConflict()
            doc=str(body.evidence_document_id) if body.evidence_document_id else None
            version=self._document_version(c,org,body.evidence_document_id) if doc else None
            try:
                changes=transition(row,body.action,body.stage_id,bool(doc),self._now())
            except ValueError:
                raise TeamConflict() from None
            if body.action in ("advance","finish"):
                stage=BY_ID[row["stage_id"]]
                required=stage["legacy_required_fields"]
                order=self._order(c,org,row["work_order_id"])
                mapped={"contract_number":order["contract_number"],"governorate":order["governorate"],
                    "village":order["area_id"],"amount":row["net_value"],"internal_invoice_number":row["number"],
                    "assignment_order_number":order["number"],"assigned_user_id":row["assignee_id"],
                    "next_follow_up":row["next_follow_up"],"required_action":row["required_action"]}
                if any(mapped.get(k) is None or mapped.get(k)=="" for k in required):
                    raise TeamConflict()
            if body.action=="request_completion":
                changes={"blocker":body.reason}
            return self._change_claim(c,actor,org,row,body.action,body.reason,changes,doc,version)

    def pipeline(self,actor,org,oid=None):
        from collections import Counter
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            rows=c.execute(text("SELECT status,workflow_version,stage_id,stage_entered_at,workflow_completed_at,next_follow_up FROM claims WHERE organization_id=:org AND (CAST(:oid AS VARCHAR) IS NULL OR work_order_id=:oid)"),{"org":org,"oid":oid}).mappings().all()
            counts=Counter()
            overdue=due=untracked=finished=0
            now=self._now()
            for row in rows:
                if row["status"]=="cancelled":
                    continue
                track=tracking_state(row,now)
                if track["stage"]:
                    counts[track["stage"]["phase_ar"]]+=1
                else:
                    untracked+=1
                overdue+=track["overdue"]
                due+=track["follow_up_due"]
                finished+=track["completed"]
            return {"phases":[{"name":p,"count":counts[p]} for p in workflow_template()["phases"]],
                    "untracked":untracked,"overdue":overdue,"follow_up_due":due,"finished":finished}

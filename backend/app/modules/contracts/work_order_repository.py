from uuid import uuid4
from sqlalchemy import text, bindparam, JSON
from sqlalchemy.exc import IntegrityError
from app.modules.organizations.team_domain import TeamMissing, TeamConflict
from .repository import ContractRepository
from .work_order_domain import number_key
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

    def _review(self,c,org,body):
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
        orders=c.execute(text("SELECT status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org AND contract_id=:id"),{"org":org,"id":cid}).mappings().all()
        report=review_order(contract,orders,body,coverage,linked)
        duplicate=c.execute(text("SELECT 1 FROM work_orders WHERE organization_id=:org AND contract_id=:id AND number_key=:key"),{"org":org,"id":cid,"key":number_key(body.number)}).scalar_one_or_none()
        report["duplicate"]=bool(duplicate)
        return contract,scope,area,report

    def preview(self,actor,org,body):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            return self._review(c,org,body)[3]

    def create_order(self,actor,org,body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                contract,scope,area,report=self._review(c,org,body)
                if report["duplicate"] or (body.status=="issued" and report["requires_review"] and not body.review_reason):
                    raise TeamConflict()
                doc=self._document_version(c,org,body.document_id) if body.document_id else None
                boq=self._document_version(c,org,body.boq_document_id,xlsx=True) if body.boq_document_id else None
                oid=str(uuid4())
                values=body.model_dump(exclude={"contract_id","scope_id","area_id","document_id","boq_document_id"})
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

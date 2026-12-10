from uuid import uuid4
from datetime import datetime
from zoneinfo import ZoneInfo
from decimal import Decimal
import json
from sqlalchemy import text, bindparam, JSON
from sqlalchemy.exc import IntegrityError

from app.modules.organizations.team_repository import SqlTeamRepository
from app.modules.organizations.team_domain import TeamMissing, TeamConflict
from .insights import contract_insights
from .timing import suggested_end
from .portfolio import portfolio_summary
from .allocation import allocation


class ContractRepository(SqlTeamRepository):
    def reference(self, actor, org):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "contracts.read")
            return [dict(r) for r in c.execute(text(
                "SELECT r.*,s.id AS adopted_id FROM scope_reference_catalog r "
                "LEFT JOIN organization_scopes s ON s.reference_code=r.code AND s.organization_id=:org "
                "ORDER BY r.display_group,r.name_ar"
            ), {"org": org}).mappings()]

    def scopes(self, actor, org, offset=0, limit=100):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "contracts.read")
            return [dict(r) for r in c.execute(text(
                "SELECT id,reference_code,name_ar,name_en,active FROM organization_scopes "
                "WHERE organization_id=:org ORDER BY name_ar,id LIMIT :limit OFFSET :offset"
            ), {"org": org, "offset": offset, "limit": limit}).mappings()]

    def adopt(self, actor, org, code=None):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "contracts.manage", write=True)
            rows = c.execute(text(
                "SELECT code,name_ar,name_en FROM scope_reference_catalog "
                "WHERE status='candidate' AND (CAST(:code AS VARCHAR) IS NULL OR code=:code)"
            ), {"code": code}).mappings().all()
            if not rows:
                raise TeamMissing()
            count = 0
            for row in rows:
                sid = str(uuid4())
                result = c.execute(text(
                    "INSERT INTO organization_scopes (organization_id,id,reference_code,name_ar,name_en) "
                    "VALUES (:org,:id,:code,:name_ar,:name_en) "
                    "ON CONFLICT (organization_id,reference_code) DO NOTHING"
                ), {**row, "org": org, "id": sid})
                if result.rowcount:
                    self._event(c, actor, org, sid, "scope.adopted")
                    count += 1
            return {"added": count}

    def create_scope(self, actor, org, body):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "contracts.manage", write=True)
            if c.execute(text("SELECT id FROM organization_scopes WHERE organization_id=:org AND lower(name_ar)=lower(:name) LIMIT 1"),
                         {"org": org, "name": body.name_ar}).scalar_one_or_none():
                raise TeamConflict()
            sid = str(uuid4())
            row = c.execute(text(
                "INSERT INTO organization_scopes (organization_id,id,name_ar,name_en) "
                "VALUES (:org,:id,:name_ar,:name_en) RETURNING id,reference_code,name_ar,name_en,active"
            ), {"org": org, "id": sid, **body.model_dump()}).mappings().one()
            self._event(c, actor, org, sid, "scope.created")
            return dict(row)

    def contracts(self, actor, org, query="", scope_id=None, offset=0, limit=50):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "contracts.read")
            return [self._contract_row(r) for r in c.execute(text(
                "SELECT t.*,s.name_ar AS scope_ar,s.name_en AS scope_en,d.filename AS document_name "
                "FROM contracts t JOIN organization_scopes s ON s.organization_id=t.organization_id AND s.id=t.scope_id "
                "LEFT JOIN document_versions d ON d.organization_id=t.organization_id AND d.document_id=t.document_id AND d.number=t.document_version "
                "WHERE t.organization_id=:org AND (CAST(:scope AS VARCHAR) IS NULL OR t.scope_id=:scope OR EXISTS (SELECT 1 FROM contract_coverage cv WHERE cv.organization_id=t.organization_id AND cv.contract_id=t.id AND cv.scope_id=:scope)) "
                "AND (strpos(lower(t.contract_number),lower(:q))>0 OR strpos(lower(coalesce(t.name,'')),lower(:q))>0 OR :q='') "
                "ORDER BY t.created_at DESC,t.id DESC LIMIT :limit OFFSET :offset"
            ), {"org": org, "scope": scope_id, "q": query, "offset": offset, "limit": limit}).mappings()]

    @staticmethod
    def _contract_row(row):
        result = dict(row)
        for key in ("contract_value", "original_value"):
            if result.get(key) is not None:
                result[key] = format(result[key], "f")
        return result

    def create_contract(self, actor, org, body):
        try:
            with self.engine.begin() as c:
                self._authorize(c, actor, org, "contracts.manage", write=True)
                scope = c.execute(text("SELECT name_ar,name_en FROM organization_scopes WHERE organization_id=:org AND id=:id AND active=true"),
                                  {"org": org, "id": str(body.scope_id)}).mappings().one_or_none()
                if scope is None:
                    raise TeamMissing()
                version = None
                if body.document_id:
                    version = c.execute(text("SELECT current_version FROM documents WHERE organization_id=:org AND id=:id AND archived_at IS NULL FOR SHARE"),
                                        {"org": org, "id": str(body.document_id)}).scalar_one_or_none()
                    if version is None:
                        raise TeamMissing()
                boq_version = None
                if body.boq_document_id:
                    boq_version = self._document_version(c, org, body.boq_document_id, xlsx=True)
                cid = str(uuid4())
                row = c.execute(text(
                    "INSERT INTO contracts (organization_id,id,scope_id,contract_number,name,contract_value,currency,start_date,end_date,document_id,document_version,client_name,sector,project_type,original_value,amount_basis,status,description,acceptance_date,duration,duration_unit,boq_document_id,boq_document_version,end_convention) "
                    "VALUES (:org,:id,:scope,:number,:name,:value,:currency,:start,:end,:document,:version,:client_name,:sector,:project_type,:original_value,:amount_basis,:status,:description,:acceptance_date,:duration,:duration_unit,:boq_document_id,:boq_version,:end_convention) RETURNING *"
                ), {"org": org, "id": cid, "scope": str(body.scope_id), "number": body.contract_number,
                    "name": body.name, "value": body.contract_value, "currency": body.currency,
                    "start": body.start_date, "end": body.end_date,
                    "document": str(body.document_id) if body.document_id else None, "version": version,
                    **body.model_dump(include={"client_name","sector","project_type","original_value","amount_basis","status","description","acceptance_date","duration","duration_unit"}),
                    "boq_document_id": str(body.boq_document_id) if body.boq_document_id else None, "boq_version": boq_version, "end_convention":body.end_convention}).mappings().one()
                self._replace_coverage(c,org,cid,str(body.scope_id),body.additional_scope_ids)
                self._event(c, actor, org, cid, "contract.created")
                return self._contract_row({**row, "scope_ar": scope["name_ar"], "scope_en": scope["name_en"]})
        except IntegrityError:
            raise TeamConflict() from None


    @staticmethod
    def _document_version(c, org, document_id, *, xlsx=False):
        row = c.execute(text("SELECT current_version,media_type FROM documents WHERE organization_id=:org AND id=:id AND archived_at IS NULL FOR SHARE"),
                        {"org": org, "id": str(document_id)}).mappings().one_or_none()
        if row is None or (xlsx and row["media_type"] != "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"):
            raise TeamMissing()
        return row["current_version"]

    @staticmethod
    def _detail(c, org, contract_id):
        row = c.execute(text(
            "SELECT t.*,s.name_ar AS scope_ar,s.name_en AS scope_en,d.filename AS document_name,b.filename AS boq_name "
            "FROM contracts t JOIN organization_scopes s ON s.organization_id=t.organization_id AND s.id=t.scope_id "
            "LEFT JOIN document_versions d ON d.organization_id=t.organization_id AND d.document_id=t.document_id AND d.number=t.document_version "
            "LEFT JOIN document_versions b ON b.organization_id=t.organization_id AND b.document_id=t.boq_document_id AND b.number=t.boq_document_version "
            "WHERE t.organization_id=:org AND t.id=:id"
        ), {"org":org,"id":contract_id}).mappings().one_or_none()
        if row is None:
            raise TeamMissing()
        adjustments = [dict(a) for a in c.execute(text(
            "SELECT a.*,d.filename AS document_name FROM contract_adjustments a JOIN document_versions d "
            "ON d.organization_id=a.organization_id AND d.document_id=a.document_id AND d.number=a.document_version "
            "WHERE a.organization_id=:org AND a.contract_id=:id ORDER BY a.effective_date DESC,a.created_at DESC,a.id"
        ), {"org":org,"id":contract_id}).mappings()]
        insights = contract_insights(row, adjustments, datetime.now(ZoneInfo("Africa/Cairo")).date())
        orders=c.execute(text("SELECT status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org AND contract_id=:id"),{"org":org,"id":contract_id}).mappings().all()
        insights["po_metrics"]=allocation(row,orders)
        coverage = ContractRepository._coverage(c,org,contract_id)
        candidate = suggested_end(row["start_date"],row["duration"],row["duration_unit"],row["end_convention"])
        insights["suggested_end"] = candidate.isoformat() if candidate else None
        if candidate and row["end_date"] and candidate != row["end_date"]:
            insights["alerts"].append({"code":"end_difference","severity":"review","evidence":{"suggested_end":candidate.isoformat(),"recorded_end":row["end_date"].isoformat()}})
        history = [dict(h) for h in c.execute(text("SELECT revision,reason,created_at,actor_id FROM contract_metadata_history WHERE organization_id=:org AND contract_id=:id ORDER BY revision DESC LIMIT 100"),{"org":org,"id":contract_id}).mappings()]
        return {"contract": ContractRepository._contract_row(row), "insights": insights, "coverage":coverage,"metadata_history":history,
                "adjustments": [{**a, "amount":format(a["amount"],"f")} for a in adjustments]}

    def detail(self, actor, org, contract_id):
        with self.engine.begin() as c:
            # Shared organization lock keeps detail and adjustment history consistent.
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"), {"org":org})
            self._authorize(c,actor,org,"contracts.read")
            return self._detail(c,org,contract_id)

    def add_adjustment(self, actor, org, contract_id, body):
        try:
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.manage",write=True)
                row = c.execute(text("SELECT contract_value,status,amount_basis FROM contracts WHERE organization_id=:org AND id=:id FOR UPDATE"),
                    {"org":org,"id":contract_id}).mappings().one_or_none()
                if row is None:
                    raise TeamMissing()
                if row["status"] in ("completed","cancelled") or row["amount_basis"] == "unknown":
                    raise TeamConflict()
                if body.effective_date > datetime.now(ZoneInfo("Africa/Cairo")).date():
                    raise TeamConflict()
                version = self._document_version(c,org,body.document_id)
                current = row["contract_value"] + (body.amount if body.direction == "increase" else -body.amount)
                if current < 0 or current >= Decimal("10000000000000000"):
                    raise TeamConflict()
                aid = str(uuid4())
                c.execute(text(
                    "INSERT INTO contract_adjustments (organization_id,id,contract_id,direction,amount,effective_date,reference,reason,document_id,document_version,actor_id) "
                    "VALUES (:org,:id,:contract,:direction,:amount,:effective_date,:reference,:reason,:document,:version,:actor)"
                ), {**body.model_dump(exclude={"document_id"}),"org":org,"id":aid,"contract":contract_id,
                    "document":str(body.document_id),"version":version,"actor":actor})
                c.execute(text("UPDATE contracts SET contract_value=:value WHERE organization_id=:org AND id=:id"),
                          {"value":current,"org":org,"id":contract_id})
                self._event(c,actor,org,contract_id,"contract.adjusted")
                return self._detail(c,org,contract_id)
        except IntegrityError:
            raise TeamConflict() from None


    @staticmethod
    def _coverage(c,org,cid):
        return [dict(r) for r in c.execute(text(
            "SELECT s.id,s.name_ar,s.name_en,s.active FROM contract_coverage cv JOIN organization_scopes s "
            "ON s.organization_id=cv.organization_id AND s.id=cv.scope_id "
            "WHERE cv.organization_id=:org AND cv.contract_id=:id ORDER BY s.name_ar,s.id"
        ),{"org":org,"id":cid}).mappings()]

    @staticmethod
    def _replace_coverage(c,org,cid,primary,scopes):
        ids = [str(s) for s in scopes]
        if primary in ids or len(set(ids)) != len(ids):
            raise TeamConflict()
        for sid in ids:
            if not c.execute(text("SELECT id FROM organization_scopes WHERE organization_id=:org AND id=:sid AND active=true"),{"org":org,"sid":sid}).scalar_one_or_none():
                raise TeamMissing()
        c.execute(text("DELETE FROM contract_coverage WHERE organization_id=:org AND contract_id=:id"),{"org":org,"id":cid})
        for sid in ids:
            c.execute(text("INSERT INTO contract_coverage (organization_id,contract_id,scope_id) VALUES (:org,:id,:sid)"),{"org":org,"id":cid,"sid":sid})

    def update_metadata(self,actor,org,cid,body):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            row=c.execute(text("SELECT * FROM contracts WHERE organization_id=:org AND id=:id FOR UPDATE"),{"org":org,"id":cid}).mappings().one_or_none()
            if row is None:
                raise TeamMissing()
            if row["metadata_revision"] != body.expected_revision:
                raise TeamConflict()
            if body.status=="cancelled" and row["status"]!="cancelled" and c.execute(text("SELECT 1 FROM work_orders WHERE organization_id=:org AND contract_id=:id AND status<>\'cancelled\' LIMIT 1"),{"org":org,"id":cid}).scalar_one_or_none():
                raise TeamConflict()
            values=body.model_dump(exclude={"reason","expected_revision","additional_scope_ids"})
            # Only the explicit metadata fields are mutable; financial values, identity,
            # primary scope and pinned document versions are never changed by this operation.
            old={k:row[k] for k in values}
            old["additional_scope_ids"]=sorted(r["id"] for r in self._coverage(c,org,cid))
            new={**values,"additional_scope_ids":sorted(str(x) for x in body.additional_scope_ids)}
            if old==new:
                return self._detail(c,org,cid)
            self._replace_coverage(c,org,cid,row["scope_id"],body.additional_scope_ids)
            rev=row["metadata_revision"]+1
            sets=",".join(f"{k}=:{k}" for k in values)
            c.execute(text(f"UPDATE contracts SET {sets},metadata_revision=:rev WHERE organization_id=:org AND id=:id"),
                      {**values,"rev":rev,"org":org,"id":cid})
            c.execute(text("INSERT INTO contract_metadata_history (organization_id,contract_id,revision,actor_id,reason,before,after) VALUES (:org,:id,:rev,:actor,:reason,:before,:after)")
                .bindparams(bindparam("before",type_=JSON),bindparam("after",type_=JSON)),
                {"org":org,"id":cid,"rev":rev,"actor":actor,"reason":body.reason,"before":json.loads(json.dumps(old,default=str)),"after":json.loads(json.dumps(new,default=str))})
            self._event(c,actor,org,cid,"contract.metadata_changed")
            return self._detail(c,org,cid)


    def area_links(self, actor, org):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.read")
            return [dict(r) for r in c.execute(text(
                "SELECT scope_id,area_id FROM scope_area_links WHERE organization_id=:org ORDER BY scope_id,area_id"
            ),{"org":org}).mappings()]

    def add_area_link(self,actor,org,scope_id,area_id):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            if scope_id == area_id:
                raise TeamConflict()
            count=c.execute(text("SELECT count(*) FROM organization_scopes WHERE organization_id=:org AND active=true AND id IN (:scope,:area)"),
                {"org":org,"scope":scope_id,"area":area_id}).scalar_one()
            if count != 2:
                raise TeamMissing()
            # A label may be linked under multiple parents, but cycles are forbidden.
            cycle=c.execute(text(
                "WITH RECURSIVE descendants(id) AS (SELECT area_id FROM scope_area_links WHERE organization_id=:org AND scope_id=:area "
                "UNION SELECT l.area_id FROM scope_area_links l JOIN descendants d ON d.id=l.scope_id WHERE l.organization_id=:org) "
                "SELECT id FROM descendants WHERE id=:scope"
            ),{"org":org,"scope":scope_id,"area":area_id}).scalar_one_or_none()
            if cycle:
                raise TeamConflict()
            result=c.execute(text("INSERT INTO scope_area_links (organization_id,scope_id,area_id) VALUES (:org,:scope,:area) ON CONFLICT DO NOTHING"),
                {"org":org,"scope":scope_id,"area":area_id})
            if result.rowcount:
                self._event(c,actor,org,scope_id,"scope.area_linked")
            return {"scope_id":scope_id,"area_id":area_id}

    def portfolio(self,actor,org):
        with self.engine.begin() as c:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"),{"org":org})
            self._authorize(c,actor,org,"contracts.read")
            rows=c.execute(text(
                "SELECT t.id,t.contract_number,t.name,t.status,t.currency,t.amount_basis,t.contract_value,t.original_value,t.end_date,t.document_id,t.boq_document_id,"
                "t.contract_value-t.original_value-coalesce(a.net,0) AS opening_difference FROM contracts t "
                "LEFT JOIN (SELECT contract_id,sum(CASE WHEN direction='increase' THEN amount ELSE -amount END) AS net "
                "FROM contract_adjustments WHERE organization_id=:org GROUP BY contract_id) a ON a.contract_id=t.id "
                "WHERE t.organization_id=:org ORDER BY t.id"
            ),{"org":org}).mappings().all()
            from collections import defaultdict
            by_contract=defaultdict(list)
            for order in c.execute(text("SELECT contract_id,status,current_value,currency,amount_basis FROM work_orders WHERE organization_id=:org"),{"org":org}).mappings():
                by_contract[order["contract_id"]].append(order)
            return portfolio_summary(rows,datetime.now(ZoneInfo("Africa/Cairo")).date(),by_contract)


    def remove_area_link(self,actor,org,scope_id,area_id):
        with self.engine.begin() as c:
            self._authorize(c,actor,org,"contracts.manage",write=True)
            result=c.execute(text("DELETE FROM scope_area_links WHERE organization_id=:org AND scope_id=:scope AND area_id=:area"),
                {"org":org,"scope":scope_id,"area":area_id})
            if result.rowcount:
                self._event(c,actor,org,scope_id,"scope.area_unlinked")
            return {"removed":bool(result.rowcount)}

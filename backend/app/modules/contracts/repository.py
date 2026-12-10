from uuid import uuid4
from datetime import datetime
from zoneinfo import ZoneInfo
from decimal import Decimal
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.modules.organizations.team_repository import SqlTeamRepository
from app.modules.organizations.team_domain import TeamMissing, TeamConflict
from .insights import contract_insights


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
                "WHERE t.organization_id=:org AND (CAST(:scope AS VARCHAR) IS NULL OR t.scope_id=:scope) "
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
                    "INSERT INTO contracts (organization_id,id,scope_id,contract_number,name,contract_value,currency,start_date,end_date,document_id,document_version,client_name,sector,project_type,original_value,amount_basis,status,description,acceptance_date,duration,duration_unit,boq_document_id,boq_document_version) "
                    "VALUES (:org,:id,:scope,:number,:name,:value,:currency,:start,:end,:document,:version,:client_name,:sector,:project_type,:original_value,:amount_basis,:status,:description,:acceptance_date,:duration,:duration_unit,:boq_document_id,:boq_version) RETURNING *"
                ), {"org": org, "id": cid, "scope": str(body.scope_id), "number": body.contract_number,
                    "name": body.name, "value": body.contract_value, "currency": body.currency,
                    "start": body.start_date, "end": body.end_date,
                    "document": str(body.document_id) if body.document_id else None, "version": version,
                    **body.model_dump(include={"client_name","sector","project_type","original_value","amount_basis","status","description","acceptance_date","duration","duration_unit"}),
                    "boq_document_id": str(body.boq_document_id) if body.boq_document_id else None, "boq_version": boq_version}).mappings().one()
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
        return {"contract": ContractRepository._contract_row(row), "insights": insights,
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

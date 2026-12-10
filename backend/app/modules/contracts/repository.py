from uuid import uuid4
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.modules.organizations.team_repository import SqlTeamRepository
from app.modules.organizations.team_domain import TeamMissing, TeamConflict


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
        result["contract_value"] = format(result["contract_value"], "f")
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
                cid = str(uuid4())
                row = c.execute(text(
                    "INSERT INTO contracts (organization_id,id,scope_id,contract_number,name,contract_value,currency,start_date,end_date,document_id,document_version) "
                    "VALUES (:org,:id,:scope,:number,:name,:value,:currency,:start,:end,:document,:version) RETURNING *"
                ), {"org": org, "id": cid, "scope": str(body.scope_id), "number": body.contract_number,
                    "name": body.name, "value": body.contract_value, "currency": body.currency,
                    "start": body.start_date, "end": body.end_date,
                    "document": str(body.document_id) if body.document_id else None, "version": version}).mappings().one()
                self._event(c, actor, org, cid, "contract.created")
                return self._contract_row({**row, "scope_ar": scope["name_ar"], "scope_en": scope["name_en"]})
        except IntegrityError:
            raise TeamConflict() from None

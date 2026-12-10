from hashlib import sha256
from uuid import uuid4

from sqlalchemy import text
from sqlalchemy.engine import Engine

from app.modules.organizations.team_domain import permits
from .domain import Document, DocumentDenied, DocumentMissing, Storage

FIELDS = "id,filename,media_type,size_bytes,sha256,uploaded_by,created_at"


class SqlDocumentsRepository:
    def __init__(self, engine: Engine, storage: Storage):
        self.engine = engine
        self.storage = storage

    def _authorize(self, c, actor, org, permission):
        # Membership writes lock this same organization row exclusively.
        c.execute(text("SELECT id FROM organizations WHERE id=:org FOR SHARE"), {"org": org})
        role = c.execute(text(
            "SELECT m.role FROM organization_memberships m "
            "JOIN organizations o ON o.id=m.organization_id "
            "JOIN identity_users u ON u.id=m.user_id "
            "WHERE m.organization_id=:org AND m.user_id=:actor "
            "AND m.active=true AND o.active=true AND u.active=true"
        ), {"org": org, "actor": actor}).scalar_one_or_none()
        if not permits(role or "", permission):
            raise DocumentDenied()

    def authorize(self, actor, org, permission):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, permission)

    def list(self, actor, org, offset, limit):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            rows = c.execute(text(
                f"SELECT {FIELDS} FROM documents WHERE organization_id=:org "
                "ORDER BY created_at DESC,id DESC LIMIT :limit OFFSET :offset"
            ), {"org": org, "offset": offset, "limit": limit}).mappings()
            return [Document(**row) for row in rows]

    def insert(self, actor, org, document, data):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.upload")
            c.execute(text(
                "INSERT INTO documents (id,organization_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at) "
                "VALUES (:id,:org,:filename,:media_type,:size_bytes,:sha256,:uploaded_by,:created_at)"
            ), {**vars(document), "org": org})
            c.execute(text(
                "INSERT INTO organization_audit (id,organization_id,actor_id,target_id,action,created_at) "
                "VALUES (:id,:org,:actor,:target,'document.uploaded',:created_at)"
            ), {"id": str(uuid4()), "org": org, "actor": actor,
                "target": document.id, "created_at": document.created_at})
            # No row becomes visible until object storage succeeds and SQL commits.
            # If commit outcome is uncertain, retain the private object for later reconciliation.
            self.storage.put(org, document.id, data)
        return document

    def download(self, actor, org, document_id):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            row = c.execute(text(
                f"SELECT {FIELDS} FROM documents WHERE organization_id=:org AND id=:id"
            ), {"org": org, "id": document_id}).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            document = Document(**row)
            data = self.storage.read(org, document_id)
            if len(data) != document.size_bytes or sha256(data).hexdigest() != document.sha256:
                raise OSError("Stored object integrity check failed")
            return document, data

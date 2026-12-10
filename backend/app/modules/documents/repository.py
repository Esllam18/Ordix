from datetime import datetime, timezone
from hashlib import sha256
from uuid import uuid4

from sqlalchemy import text
from sqlalchemy.engine import Engine

from app.modules.organizations.team_domain import permits
from .domain import Document, DocumentDenied, DocumentMissing, Storage

FIELDS = "id,filename,media_type,size_bytes,sha256,uploaded_by,created_at,archived_at,folder_id,current_version"


class SqlDocumentsRepository:
    def __init__(self, engine: Engine, storage: Storage):
        self.engine = engine
        self.storage = storage

    @property
    def write_backend(self):
        return getattr(self.storage, 'write_backend', 'local')

    def read_object(self, backend, org, obj):
        if hasattr(self.storage, 'for_backend'):
            return self.storage.for_backend(backend).read(org, obj)
        if backend != 'local':
            raise OSError('Original storage backend unavailable')
        return self.storage.read(org, obj)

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

    def _check_folder(self, c, org, folder):
        if folder is not None and c.execute(text('SELECT id FROM document_folders WHERE organization_id=:org AND id=:folder'), {'org': org, 'folder': folder}).scalar_one_or_none() is None:
            raise DocumentMissing()

    def list(self, actor, org, offset, limit, *, query='', media='', archived=False, sort='newest', folder=None):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            conditions = ["organization_id=:org", "archived_at IS NOT NULL" if archived else "archived_at IS NULL"]
            params = {"org": org, "offset": offset, "limit": limit}
            if folder == "":
                conditions.append("folder_id IS NULL")
            elif folder is not None:
                self._check_folder(c, org, folder)
                conditions.append("folder_id=:folder")
                params["folder"] = folder
            if query:
                conditions.append("strpos(lower(filename), lower(:query)) > 0")
                params["query"] = query
            if media:
                conditions.append("media_type=:media")
                params["media"] = media
            order = {"newest": "created_at DESC,id DESC", "oldest": "created_at ASC,id ASC",
                     "name": "lower(filename) ASC,id ASC", "largest": "size_bytes DESC,id DESC"}[sort]
            where = " AND ".join(conditions)
            rows = c.execute(text(
                f"SELECT {FIELDS} FROM documents WHERE {where} ORDER BY {order} LIMIT :limit OFFSET :offset"
            ), params).mappings()
            return [Document(**row) for row in rows]

    def insert(self, actor, org, document, data):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.upload")
            self._check_folder(c, org, document.folder_id)
            c.execute(text(
                "INSERT INTO documents (id,organization_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at,folder_id) "
                "VALUES (:id,:org,:filename,:media_type,:size_bytes,:sha256,:uploaded_by,:created_at,:folder_id)"
            ), {**vars(document), "org": org})
            c.execute(text(
                "INSERT INTO organization_audit (id,organization_id,actor_id,target_id,action,created_at) "
                "VALUES (:id,:org,:actor,:target,'document.uploaded',:created_at)"
            ), {"id": str(uuid4()), "org": org, "actor": actor,
                "target": document.id, "created_at": document.created_at})
            c.execute(text("INSERT INTO document_versions (organization_id,document_id,number,object_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at,storage_backend) "
                           "VALUES (:org,:id,1,:id,:filename,:media_type,:size_bytes,:sha256,:uploaded_by,:created_at,:backend)"),
                      {**vars(document), "org": org, "backend": self.write_backend})
            # No row becomes visible until object storage succeeds and SQL commits.
            # If commit outcome is uncertain, retain the private object for later reconciliation.
            self.storage.put(org, document.id, data)
        return document

    def set_archived(self, actor, org, document_id, archived):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.archive")
            params = {"org": org, "id": document_id}
            row = c.execute(text(
                f"SELECT {FIELDS} FROM documents WHERE organization_id=:org AND id=:id FOR UPDATE"
            ), params).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            if (row["archived_at"] is not None) == archived:
                return Document(**row)
            now = datetime.now(timezone.utc)
            updated = c.execute(text(
                f"UPDATE documents SET archived_at=:archived_at WHERE organization_id=:org AND id=:id RETURNING {FIELDS}"
            ), {**params, "archived_at": now if archived else None}).mappings().one()
            c.execute(text(
                "INSERT INTO organization_audit (id,organization_id,actor_id,target_id,action,created_at) "
                "VALUES (:id,:org,:actor,:target,:action,:now)"
            ), {"id": str(uuid4()), "org": org, "actor": actor, "target": document_id,
                "action": "document.archived" if archived else "document.restored", "now": now})
            return Document(**updated)

    def download(self, actor, org, document_id):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            row = c.execute(text(
                f"SELECT {FIELDS},current_object_id FROM documents WHERE organization_id=:org AND id=:id"
            ), {"org": org, "id": document_id}).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            values = dict(row)
            object_id = values.pop("current_object_id") or document_id
            document = Document(**values)
            backend = c.execute(text("SELECT storage_backend FROM document_versions WHERE organization_id=:org AND document_id=:id AND number=:number AND object_id=:obj"),
                                {"org": org, "id": document_id, "number": document.current_version, "obj": object_id}).scalar_one_or_none()
            if backend is None:
                raise OSError("Missing current version storage metadata")
            data = self.read_object(backend, org, object_id)
            if len(data) != document.size_bytes or sha256(data).hexdigest() != document.sha256:
                raise OSError("Stored object integrity check failed")
            return document, data

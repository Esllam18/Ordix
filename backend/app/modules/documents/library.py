"""Library operations reuse the authenticated document repository transaction boundary."""
from datetime import datetime, timezone
from hashlib import sha256
from uuid import uuid4
import unicodedata

from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from .domain import DocumentInvalid, DocumentMissing, validate_file
from .repository import FIELDS, SqlDocumentsRepository


def folder_name(name):
    value = name.strip()
    if not 1 <= len(value) <= 100 or value in (".", "..") or any(
        c in '/\\' or unicodedata.category(c).startswith("C") for c in value
    ):
        raise DocumentInvalid()
    return value


class LibraryRepository(SqlDocumentsRepository):
    def _event(self, c, actor, org, target, action):
        c.execute(text("INSERT INTO organization_audit (id,organization_id,actor_id,target_id,action,created_at) "
                       "VALUES (:id,:org,:actor,:target,:action,:now)"),
                  {"id": str(uuid4()), "org": org, "actor": actor, "target": target,
                   "action": action, "now": datetime.now(timezone.utc)})

    def folders(self, actor, org):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            return [dict(r) for r in c.execute(text(
                "SELECT id,parent_id,name FROM document_folders WHERE organization_id=:org ORDER BY lower(name),id LIMIT 500"
            ), {"org": org}).mappings()]

    def create_folder(self, actor, org, name, parent):
        name = folder_name(name)
        try:
            with self.engine.begin() as c:
                c.execute(text("SELECT id FROM organizations WHERE id=:org FOR UPDATE"), {"org": org})
                self._authorize(c, actor, org, "documents.organize")
                self._check_folder(c, org, parent)
                if c.execute(text("SELECT count(*) FROM document_folders WHERE organization_id=:org"), {"org": org}).scalar_one() >= 500:
                    raise DocumentInvalid()
                result = {"id": str(uuid4()), "parent_id": parent, "name": name}
                c.execute(text("INSERT INTO document_folders (id,organization_id,parent_id,name) VALUES (:id,:org,:parent_id,:name)"),
                          {**result, "org": org})
                self._event(c, actor, org, result["id"], "folder.created")
                return result
        except IntegrityError:
            raise DocumentInvalid() from None

    def move(self, actor, org, doc_id, folder):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.organize")
            self._check_folder(c, org, folder)
            row = c.execute(text("SELECT folder_id FROM documents WHERE organization_id=:org AND id=:id FOR UPDATE"),
                            {"org": org, "id": doc_id}).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            if row["folder_id"] != folder:
                c.execute(text("UPDATE documents SET folder_id=:folder WHERE organization_id=:org AND id=:id"),
                          {"org": org, "id": doc_id, "folder": folder})
                self._event(c, actor, org, doc_id, "document.moved")

    def versions(self, actor, org, doc_id):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            if c.execute(text("SELECT id FROM documents WHERE organization_id=:org AND id=:id"),
                         {"org": org, "id": doc_id}).scalar_one_or_none() is None:
                raise DocumentMissing()
            return [dict(r) for r in c.execute(text(
                "SELECT number,filename,media_type,size_bytes,sha256,uploaded_by,created_at FROM document_versions "
                "WHERE organization_id=:org AND document_id=:id ORDER BY number DESC LIMIT 100"
            ), {"org": org, "id": doc_id}).mappings()]

    def add_version(self, actor, org, doc_id, filename, data):
        media = validate_file(filename, data)
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.upload")
            row = c.execute(text(f"SELECT {FIELDS} FROM documents WHERE organization_id=:org AND id=:id FOR UPDATE"),
                            {"org": org, "id": doc_id}).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            if row["archived_at"] is not None or row["media_type"] != media or row["current_version"] >= 100:
                raise DocumentInvalid()
            version = row["current_version"] + 1
            obj = str(uuid4())
            params = {"org": org, "id": doc_id, "number": version, "object": obj, "filename": filename,
                      "media": media, "size": len(data), "digest": sha256(data).hexdigest(),
                      "actor": actor, "now": datetime.now(timezone.utc), "backend": self.write_backend}
            c.execute(text("INSERT INTO document_versions (organization_id,document_id,number,object_id,filename,media_type,size_bytes,sha256,uploaded_by,created_at,storage_backend) "
                           "VALUES (:org,:id,:number,:object,:filename,:media,:size,:digest,:actor,:now,:backend)"), params)
            c.execute(text("UPDATE documents SET current_version=:number,current_object_id=:object,size_bytes=:size,sha256=:digest "
                           "WHERE organization_id=:org AND id=:id"), params)
            self._event(c, actor, org, doc_id, "document.version_added")
            self.storage.put(org, obj, data)
            return version

    def version_content(self, actor, org, doc_id, number):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "documents.read")
            row = c.execute(text("SELECT object_id,filename,size_bytes,sha256,storage_backend FROM document_versions "
                                 "WHERE organization_id=:org AND document_id=:id AND number=:number"),
                            {"org": org, "id": doc_id, "number": number}).mappings().one_or_none()
            if row is None:
                raise DocumentMissing()
            data = self.read_object(row["storage_backend"], org, row["object_id"])
            if len(data) != row["size_bytes"] or sha256(data).hexdigest() != row["sha256"]:
                raise OSError("Stored version integrity check failed")
            return row["filename"], data

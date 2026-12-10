from hashlib import sha256
from threading import BoundedSemaphore
from sqlalchemy import text
from app.modules.organizations.team_domain import TeamMissing, TeamConflict
from app.modules.documents.repository import SqlDocumentsRepository
from app.modules.documents.storage_config import storage_router
from .repository import ContractRepository
from .boq_extract import preview,BoqInvalid

_slots=BoundedSemaphore(2)


class BoqPreviewRepository(ContractRepository):
    def read_preview(self,actor,org,kind,record_id,sheet,first,last,columns):
        if not _slots.acquire(blocking=False):
            raise TeamConflict()
        try:
            table={"contract":"contracts","work-order":"work_orders"}[kind]
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.read")
                row=c.execute(text(
                    f"SELECT v.document_id,v.number,v.object_id,v.storage_backend,v.sha256,v.size_bytes,v.filename,v.media_type "
                    f"FROM {table} t JOIN document_versions v ON v.organization_id=t.organization_id AND v.document_id=t.boq_document_id AND v.number=t.boq_document_version "
                    "WHERE t.organization_id=:org AND t.id=:id"),{"org":org,"id":record_id}).mappings().one_or_none()
                if row is None or row["media_type"]!="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":
                    raise TeamMissing()
                source=dict(row)
            store=SqlDocumentsRepository(self.engine,storage_router())
            data=store.read_object(source["storage_backend"],org,source["object_id"])
            if len(data)!=source["size_bytes"] or sha256(data).hexdigest()!=source["sha256"]:
                raise TeamConflict()
            result=preview(data,sheet,first,last,columns)
            # Reauthorize before disclosing content, in case membership changed during extraction.
            with self.engine.begin() as c:
                self._authorize(c,actor,org,"contracts.read")
            return {"document_id":source["document_id"],"version":source["number"],
                    "filename":source["filename"],"sha256":source["sha256"],**result}
        except (BoqInvalid,OSError):
            raise TeamConflict() from None
        finally:
            _slots.release()

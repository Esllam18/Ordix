from datetime import datetime, timezone
from hashlib import sha256
from uuid import uuid4

from .domain import Document, DocumentsRepository, validate_file


class DocumentService:
    def __init__(self, repository: DocumentsRepository):
        self.repository = repository

    def authorize_upload(self, actor, org):
        self.repository.authorize(actor, org, "documents.upload")

    def list(self, actor, org, offset, limit, *, query='', media='', archived=False, sort='newest', folder=None):
        return self.repository.list(actor, org, offset, limit, query=query.strip(), media=media, archived=archived, sort=sort, folder=folder)

    def set_archived(self, actor, org, document_id, archived):
        return self.repository.set_archived(actor, org, document_id, archived)

    def upload(self, actor, org, filename, data, folder=None):
        media = validate_file(filename, data)
        doc = Document(str(uuid4()), filename, media, len(data),
                       sha256(data).hexdigest(), actor, datetime.now(timezone.utc), folder_id=folder)
        return self.repository.insert(actor, org, doc, data)

    def download(self, actor, org, document_id):
        return self.repository.download(actor, org, document_id)

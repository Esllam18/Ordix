from uuid import uuid4
from fastapi.testclient import TestClient

from app.main import app
from app.modules.identity.application import InvalidCredentials
from app.modules.identity.domain import User
from app.modules.identity.router import identity_service
from app.modules.documents.application import DocumentService
from app.modules.documents.domain import MAX_BYTES, DocumentDenied, DocumentMissing
from app.modules.documents.router import service

ORG, OTHER = str(uuid4()), str(uuid4())


class Identity:
    def authenticate(self, token):
        if token not in ("owner", "member"):
            raise InvalidCredentials()
        return User(token, token + "@example.test", token, "unused", True)


class Repository:
    def __init__(self):
        self.records = {}

    def authorize(self, actor, org, permission):
        if actor != "owner" or org != ORG:
            raise DocumentDenied()

    def list(self, actor, org, offset, limit, **filters):
        self.authorize(actor, org, "documents.read")
        return [doc for doc, data in self.records.values()][offset:offset + limit]

    def insert(self, actor, org, doc, data):
        self.authorize(actor, org, "documents.upload")
        self.records[doc.id] = (doc, data)
        return doc

    def download(self, actor, org, document_id):
        self.authorize(actor, org, "documents.read")
        if document_id not in self.records:
            raise DocumentMissing()
        return self.records[document_id]


def test_upload_download_and_denied_requests():
    app.dependency_overrides[identity_service] = Identity
    repository = Repository()
    app.dependency_overrides[service] = lambda: DocumentService(repository)
    owner = {"Authorization": "Bearer owner", "Content-Type": "application/octet-stream"}
    member = {"Authorization": "Bearer member", "Content-Type": "application/octet-stream"}
    path = f"/api/v1/organizations/{ORG}/documents"
    other = f"/api/v1/organizations/{OTHER}/documents"
    try:
        with TestClient(app) as client:
            assert client.get(path).status_code == 401
            assert client.get(path, headers=member).status_code == 404
            assert client.post(path, headers=member, params={"filename": "x.pdf"}, content=b"%PDF-1.7").status_code == 404
            assert client.post(path, headers=owner, params={"filename": "x.pdf"}, content=b"wrong").status_code == 422
            assert client.post(path, headers=owner, params={"filename": "x.pdf"}, content=b"x" * (MAX_BYTES + 1)).status_code == 413
            assert client.get(path, headers=owner).json() == []
            response = client.post(path, headers=owner, params={"filename": "ملف.pdf"}, content=b"%PDF-1.7")
            assert response.status_code == 201
            doc = response.json()
            assert doc["filename"] == "ملف.pdf"
            assert len(client.get(path, headers=owner).json()) == 1
            tail = f"/{doc['id']}/content"
            download = client.get(path + tail, headers=owner)
            assert download.content == b"%PDF-1.7"
            assert download.headers["content-disposition"].startswith("attachment;")
            assert download.headers["cache-control"] == "no-store"
            assert client.get(other + tail, headers=owner).status_code == 404
            assert client.get(path + tail, headers=member).status_code == 404
    finally:
        app.dependency_overrides.pop(identity_service, None)
        app.dependency_overrides.pop(service, None)

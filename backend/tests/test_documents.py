from uuid import uuid4

import pytest

from app.modules.documents.domain import DocumentInvalid, validate_file, MAX_BYTES
from app.modules.documents.storage import LocalStorage
from app.modules.documents.application import DocumentService


@pytest.mark.parametrize("name,data", [
    ("../test.pdf", b"%PDF-1.7"), ("test.exe", b"%PDF-1.7"),
    ("test.png", b"%PDF-1.7"), ("test.pdf", b""),
    ("test.pdf", b"%PDF-" + b"x" * MAX_BYTES),
    ("test\n.pdf", b"%PDF-1.7"),
])
def test_reject_invalid_files(name, data):
    with pytest.raises(DocumentInvalid):
        validate_file(name, data)


def test_private_storage_roundtrip(tmp_path):
    org, doc = str(uuid4()), str(uuid4())
    store = LocalStorage(tmp_path)
    store.put(org, doc, b"%PDF-1.7")
    assert store.read(org, doc) == b"%PDF-1.7"
    with pytest.raises(FileNotFoundError):
        store.read(str(uuid4()), doc)
    with pytest.raises(ValueError):
        store.read("..", doc)
    with pytest.raises(FileExistsError):
        store.put(org, doc, b"other")


def test_service_uses_generated_identity_and_digest():
    class Repo:
        def insert(self, actor, org, document, data):
            assert document.uploaded_by == actor
            assert document.size_bytes == len(data)
            return document
    svc = DocumentService(Repo())
    doc = svc.upload("actor", "org", "ملف.pdf", b"%PDF-1.7")
    assert doc.media_type == "application/pdf"
    assert len(doc.sha256) == 64
    assert doc.id != doc.filename

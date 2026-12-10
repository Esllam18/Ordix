"""Opt-in test with a random schema and temporary object storage."""
import os
from uuid import uuid4

import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

from app.core.database import database_url
from app.modules.documents.application import DocumentService
from app.modules.documents.domain import DocumentDenied, DocumentMissing, DocumentInvalid
from app.modules.documents.repository import SqlDocumentsRepository
from app.modules.documents.storage import LocalStorage
from app.modules.documents.storage_config import StorageRouter
from app.modules.documents.library import LibraryRepository

pytestmark = pytest.mark.skipif(os.environ.get("ORDIX_TEST_POSTGRES") != "1",
                                reason="Enable local PostgreSQL integration explicitly")


def test_real_document_repository(tmp_path):
    url = make_url(database_url())
    assert url.host in ("127.0.0.1", "localhost") and url.database == "ordix" and url.port == 5434
    schema = "ordix_test_" + uuid4().hex
    root = create_engine(url)
    engine = None
    org, other = str(uuid4()), str(uuid4())
    try:
        with root.begin() as c:
            c.execute(text(f"CREATE SCHEMA {schema}"))
        engine = create_engine(url, connect_args={"options": f"-csearch_path={schema}"})
        with engine.begin() as c:
            c.execute(text("CREATE TABLE identity_users (id TEXT PRIMARY KEY, active BOOLEAN)"))
            c.execute(text("CREATE TABLE organizations (id TEXT PRIMARY KEY, active BOOLEAN)"))
            c.execute(text("CREATE TABLE organization_memberships (organization_id TEXT, user_id TEXT, role TEXT, active BOOLEAN, PRIMARY KEY(organization_id,user_id))"))
            c.execute(text("CREATE TABLE documents (id TEXT PRIMARY KEY, organization_id TEXT, filename TEXT, media_type TEXT, size_bytes INTEGER, sha256 TEXT, uploaded_by TEXT, created_at TIMESTAMPTZ, archived_at TIMESTAMPTZ, folder_id TEXT, current_version INTEGER DEFAULT 1, current_object_id TEXT)"))
            c.execute(text("CREATE TABLE document_folders (id TEXT PRIMARY KEY, organization_id TEXT, parent_id TEXT, name TEXT)"))
            c.execute(text("CREATE TABLE document_versions (organization_id TEXT, document_id TEXT, number INTEGER, object_id TEXT, filename TEXT, media_type TEXT, size_bytes INTEGER, sha256 TEXT, uploaded_by TEXT, created_at TIMESTAMPTZ, storage_backend TEXT NOT NULL DEFAULT 'local', PRIMARY KEY(document_id,number))"))
            c.execute(text("CREATE TABLE organization_audit (id TEXT PRIMARY KEY, organization_id TEXT, actor_id TEXT, target_id TEXT, action TEXT, created_at TIMESTAMPTZ)"))
            c.execute(text("INSERT INTO identity_users VALUES ('owner',true),('member',true)"))
            c.execute(text("INSERT INTO organizations VALUES (:org,true),(:other,true)"), {"org": org, "other": other})
            c.execute(text("INSERT INTO organization_memberships VALUES (:org,'owner','owner',true),(:org,'member','member',true),(:other,'owner','owner',true)"), {"org": org, "other": other})
        store = LocalStorage(tmp_path)
        svc = DocumentService(SqlDocumentsRepository(engine, store))
        doc = svc.upload("owner", org, "test.pdf", b"%PDF-1.7")
        assert svc.download("owner", org, doc.id)[1] == b"%PDF-1.7"
        assert svc.list("owner", other, 0, 50) == []
        with pytest.raises(DocumentMissing):
            svc.download("owner", other, doc.id)
        with pytest.raises(DocumentDenied):
            svc.list("member", org, 0, 50)
        class BrokenStorage(LocalStorage):
            def put(self, organization_id, document_id, data):
                raise OSError("synthetic storage failure")
        broken = DocumentService(SqlDocumentsRepository(engine, BrokenStorage(tmp_path)))
        with pytest.raises(OSError):
            broken.upload("owner", org, "failed.pdf", b"%PDF-1.7")
        assert len(svc.list("owner", org, 0, 50)) == 1
        with engine.connect() as c:
            assert c.execute(text("SELECT count(*) FROM organization_audit")).scalar_one() == 1
        assert svc.list("owner", org, 0, 50, query="TEST")[0].id == doc.id
        assert svc.list("owner", org, 0, 50, query="%") == []
        assert svc.list("owner", org, 0, 50, media="image/png") == []
        assert svc.set_archived("owner", org, doc.id, True).archived_at is not None
        assert svc.list("owner", org, 0, 50) == []
        assert svc.list("owner", org, 0, 50, archived=True)[0].id == doc.id
        svc.set_archived("owner", org, doc.id, True)
        assert svc.download("owner", org, doc.id)[1] == b"%PDF-1.7"
        with pytest.raises(DocumentMissing):
            svc.set_archived("owner", other, doc.id, False)
        with pytest.raises(DocumentDenied):
            svc.set_archived("member", org, doc.id, False)
        assert svc.set_archived("owner", org, doc.id, False).archived_at is None
        with engine.connect() as c:
            assert c.execute(text("SELECT count(*) FROM organization_audit")).scalar_one() == 3
        store._path(org, doc.id).write_bytes(b"tampered")
        with pytest.raises(OSError):
            svc.download("owner", org, doc.id)
        store._path(org, doc.id).write_bytes(b"%PDF-1.7")
        library = LibraryRepository(engine, store)
        parent = library.create_folder("owner", org, "Projects", None)
        child = library.create_folder("owner", org, "Drawings", parent["id"])
        foreign = library.create_folder("owner", other, "Other", None)
        with pytest.raises(DocumentMissing):
            library.create_folder("owner", org, "Invalid", foreign["id"])
        with pytest.raises(DocumentMissing):
            library.move("owner", org, doc.id, foreign["id"])
        with pytest.raises(DocumentDenied):
            library.move("member", org, doc.id, child["id"])
        library.move("owner", org, doc.id, child["id"])
        assert svc.list("owner", org, 0, 50, folder="") == []
        assert svc.list("owner", org, 0, 50, folder=child["id"])[0].id == doc.id
        assert len(library.folders("owner", org)) == 2
        with pytest.raises(DocumentMissing):
            svc.upload("owner", org, "wrong.pdf", b"%PDF-1.7", foreign["id"])
        assert library.add_version("owner", org, doc.id, "revision.pdf", b"%PDF-1.7 revised") == 2
        assert svc.download("owner", org, doc.id)[1] == b"%PDF-1.7 revised"
        assert library.version_content("owner", org, doc.id, 1)[1] == b"%PDF-1.7"
        assert library.version_content("owner", org, doc.id, 2)[1] == b"%PDF-1.7 revised"
        assert [v["number"] for v in library.versions("owner", org, doc.id)] == [2, 1]
        with pytest.raises(DocumentMissing):
            library.version_content("owner", other, doc.id, 1)
        with pytest.raises(DocumentInvalid):
            library.add_version("owner", org, doc.id, "wrong.png", b"\x89PNG\r\n\x1a\n")
        with pytest.raises(OSError):
            LibraryRepository(engine, BrokenStorage(tmp_path)).add_version("owner", org, doc.id, "failed.pdf", b"%PDF-1.7 failed")
        assert [v["number"] for v in library.versions("owner", org, doc.id)] == [2, 1]
        remote_sim = LocalStorage(tmp_path / "simulated_remote")
        mixed = StorageRouter({"local": store, "r2:test": remote_sim}, "r2:test")
        mixed_library = LibraryRepository(engine, mixed)
        assert mixed_library.add_version("owner", org, doc.id, "remote.pdf", b"%PDF-1.7 remote") == 3
        assert mixed_library.version_content("owner", org, doc.id, 1)[1] == b"%PDF-1.7"
        assert mixed_library.version_content("owner", org, doc.id, 3)[1] == b"%PDF-1.7 remote"
        assert mixed_library.download("owner", org, doc.id)[1] == b"%PDF-1.7 remote"
        with pytest.raises(OSError):
            svc.download("owner", org, doc.id)
        # Changing the write preference must not change previous read routing.
        local_writes = LibraryRepository(engine, StorageRouter(mixed.stores, "local"))
        assert local_writes.download("owner", org, doc.id)[1] == b"%PDF-1.7 remote"
        assert local_writes.add_version("owner", org, doc.id, "local.pdf", b"%PDF-1.7 local") == 4
        assert local_writes.version_content("owner", org, doc.id, 3)[1] == b"%PDF-1.7 remote"
        assert svc.download("owner", org, doc.id)[1] == b"%PDF-1.7 local"
        svc.set_archived("owner", org, doc.id, True)
        with pytest.raises(DocumentInvalid):
            library.add_version("owner", org, doc.id, "archived.pdf", b"%PDF-1.7 archived")
        with engine.begin() as c:
            c.execute(text("UPDATE organization_memberships SET active=false WHERE organization_id=:org"), {"org": org})
        with pytest.raises(DocumentDenied):
            svc.download("owner", org, doc.id)
    finally:
        if engine is not None:
            engine.dispose()
        with root.begin() as c:
            c.execute(text(f"DROP SCHEMA IF EXISTS {schema} CASCADE"))
        root.dispose()

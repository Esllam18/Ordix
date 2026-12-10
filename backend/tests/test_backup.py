import hashlib
import json
from uuid import uuid4

import pytest

from app.modules.documents.backup import digest, object_path, verify_backup, checked_bytes
from app.modules.documents.storage import LocalStorage
from app.modules.documents.storage_config import StorageRouter


def test_backup_verification_detects_corruption(tmp_path):
    org, obj = str(uuid4()), str(uuid4())
    dump = tmp_path / "database.dump"
    dump.write_bytes(b"synthetic database dump")
    path = object_path(tmp_path, org, obj)
    path.parent.mkdir(parents=True)
    path.write_bytes(b"original")
    row = {"organization_id": org, "object_id": obj, "storage_backend": "local",
           "size_bytes": 8, "sha256": hashlib.sha256(b"original").hexdigest()}
    manifest = {"format": 1, "revisions": ["0009_storage_location"],
                "database_sha256": digest(dump), "objects": [row]}
    (tmp_path / "manifest.json").write_text(json.dumps(manifest))
    assert verify_backup(tmp_path) == manifest
    path.write_bytes(b"tampered")
    with pytest.raises(ValueError):
        verify_backup(tmp_path)
    path.write_bytes(b"original")
    dump.write_bytes(b"wrong")
    with pytest.raises(ValueError):
        verify_backup(tmp_path)


def test_storage_integrity_and_canonical_path(tmp_path):
    org, obj = str(uuid4()), str(uuid4())
    store = LocalStorage(tmp_path)
    router = StorageRouter({"local": store})
    store.put(org, obj, b"file")
    row = {"organization_id": org, "object_id": obj, "storage_backend": "local",
           "size_bytes": 4, "sha256": hashlib.sha256(b"file").hexdigest()}
    assert checked_bytes(router, row) == b"file"
    with pytest.raises(OSError):
        checked_bytes(router, {**row, "sha256": "bad"})
    with pytest.raises(ValueError):
        object_path(tmp_path, "../outside", obj)

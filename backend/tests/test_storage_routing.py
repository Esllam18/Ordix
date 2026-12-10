from io import BytesIO
from uuid import uuid4
from unittest.mock import Mock
import pytest
from app.modules.documents.storage import LocalStorage
from app.modules.documents.storage_config import R2Storage, StorageRouter


def test_mixed_storage(tmp_path):
    local = LocalStorage(tmp_path)
    remote = Mock()
    org, obj = str(uuid4()), str(uuid4())
    local.put(org, obj, b"old")
    router = StorageRouter({"local": local, "r2:test": remote}, "r2:test")
    router.put(org, obj, b"new")
    remote.put.assert_called_once_with(org, obj, b"new")
    assert router.for_backend("local").read(org, obj) == b"old"
    with pytest.raises(OSError):
        router.for_backend("r2:other")


def test_r2_uses_private_immutable_keys():
    client = Mock()
    storage = R2Storage(client, "private-bucket")
    org, obj = str(uuid4()), str(uuid4())
    storage.put(org, obj, b"file")
    client.put_object.assert_called_once_with(Bucket="private-bucket", Key=f"ordix/{org}/{obj}",
        Body=b"file", ContentType="application/octet-stream", IfNoneMatch="*")
    body = BytesIO(b"file")
    client.get_object.return_value = {"Body": body, "ContentLength": 4}
    assert storage.read(org, obj) == b"file"
    assert body.closed
    with pytest.raises(ValueError):
        storage.key("../bad", obj)

def test_r2_rejects_oversized_and_short_reads():
    client = Mock()
    storage = R2Storage(client, "private-bucket")
    org, obj = str(uuid4()), str(uuid4())
    body = BytesIO(b"file")
    client.get_object.return_value = {"Body": body, "ContentLength": 5}
    with pytest.raises(OSError):
        storage.read(org, obj)
    assert body.closed
    body = BytesIO(b"x")
    client.get_object.return_value = {"Body": body, "ContentLength": 10 * 1024 * 1024 + 1}
    with pytest.raises(OSError):
        storage.read(org, obj)
    assert body.closed

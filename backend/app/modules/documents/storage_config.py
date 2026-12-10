"""Explicit per-object storage routing. No public links or automatic migration."""
import os
import re
from functools import lru_cache
from uuid import UUID

from dotenv import load_dotenv
from app.core.database import ROOT
from .domain import MAX_OBJECT_BYTES
from .storage import LocalStorage


class R2Storage:
    def __init__(self, client, bucket):
        self.client = client
        self.bucket = bucket

    @staticmethod
    def key(org, obj):
        return f"ordix/{UUID(org)}/{UUID(obj)}"

    def put(self, org, obj, data):
        from botocore.exceptions import BotoCoreError, ClientError
        if not 0 < len(data) <= MAX_OBJECT_BYTES:
            raise OSError("Invalid object size")
        try:
            self.client.put_object(Bucket=self.bucket, Key=self.key(org, obj),
                                   Body=data, ContentType="application/octet-stream",
                                   IfNoneMatch="*")
        except (BotoCoreError, ClientError):
            raise OSError("Private storage write failed") from None

    def read(self, org, obj):
        from botocore.exceptions import BotoCoreError, ClientError
        try:
            response = self.client.get_object(Bucket=self.bucket, Key=self.key(org, obj))
            stream = response["Body"]
            try:
                if not 0 < response["ContentLength"] <= MAX_OBJECT_BYTES:
                    raise OSError("Invalid stored object size")
                data = stream.read(MAX_OBJECT_BYTES + 1)
                if len(data) != response["ContentLength"]:
                    raise OSError("Incomplete object")
                return data
            finally:
                stream.close()
        except (BotoCoreError, ClientError):
            raise OSError("Private storage read failed") from None

    def keys(self):
        from botocore.exceptions import BotoCoreError, ClientError
        try:
            for page in self.client.get_paginator("list_objects_v2").paginate(Bucket=self.bucket, Prefix="ordix/"):
                for item in page.get("Contents", []):
                    parts = item["Key"].split("/")
                    if len(parts) == 3:
                        try:
                            org, obj = str(UUID(parts[1])), str(UUID(parts[2]))
                            if item["Key"] == self.key(org, obj):
                                yield org, obj
                        except ValueError:
                            continue
        except (BotoCoreError, ClientError):
            raise OSError("Private storage inventory failed") from None


class StorageRouter:
    def __init__(self, stores, write_backend="local"):
        if write_backend not in stores:
            raise RuntimeError("Configured write storage is unavailable")
        self.stores = stores
        self.write_backend = write_backend

    def for_backend(self, backend):
        try:
            return self.stores[backend]
        except KeyError:
            raise OSError("Original storage backend is not configured") from None

    def put(self, org, obj, data):
        self.for_backend(self.write_backend).put(org, obj, data)


@lru_cache(maxsize=1)
def storage_router():
    load_dotenv(ROOT / ".env", override=False)
    mode = os.environ.get("ORDIX_STORAGE", "local").strip()
    if mode not in ("local", "r2"):
        raise RuntimeError("Invalid ORDIX_STORAGE")
    stores = {"local": LocalStorage(ROOT / ".local" / "documents")}
    values = [os.environ.get("ORDIX_R2_" + k, "").strip()
              for k in ("ACCOUNT_ID", "BUCKET", "ACCESS_KEY_ID", "SECRET_ACCESS_KEY")]
    backend = None
    if any(values):
        account, bucket, key, secret = values
        if not all(values) or not re.fullmatch(r"[a-f0-9]{32}", account) or not re.fullmatch(r"[a-z0-9][a-z0-9-]{1,62}", bucket):
            raise RuntimeError("Incomplete or invalid R2 configuration")
        import boto3
        from botocore.config import Config
        backend = f"r2:{account}:{bucket}"
        client = boto3.client("s3", endpoint_url=f"https://{account}.r2.cloudflarestorage.com",
                              aws_access_key_id=key, aws_secret_access_key=secret, region_name="auto",
                              config=Config(signature_version="s3v4", connect_timeout=5, read_timeout=15,
                                            retries={"total_max_attempts": 1},
                                            request_checksum_calculation="when_required",
                                            response_checksum_validation="when_required"))
        stores[backend] = R2Storage(client, bucket)
    if mode == "r2" and backend is None:
        raise RuntimeError("R2 credentials required")
    return StorageRouter(stores, backend if mode == "r2" else "local")

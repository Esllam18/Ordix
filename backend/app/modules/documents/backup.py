"""Local operator backup, integrity verification and report-only reconciliation."""
import argparse
import hashlib
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from uuid import UUID, uuid4

from sqlalchemy import text
from sqlalchemy.engine import make_url

from app.core.database import ROOT, get_engine, database_url, expected_migration_heads
from .domain import MAX_OBJECT_BYTES
from .storage_config import storage_router


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def object_path(root, org, obj):
    if str(UUID(org)) != org or str(UUID(obj)) != obj:
        raise ValueError("Noncanonical object key")
    return root / "objects" / org / obj


def rows(connection):
    return [dict(row) for row in connection.execute(text(
        "SELECT organization_id,object_id,storage_backend,size_bytes,sha256 "
        "FROM document_versions ORDER BY organization_id,object_id"
    )).mappings()]


def checked_bytes(router, row):
    data = router.for_backend(row["storage_backend"]).read(row["organization_id"], row["object_id"])
    if len(data) != row["size_bytes"] or hashlib.sha256(data).hexdigest() != row["sha256"]:
        raise OSError("Object integrity mismatch")
    return data


def require_local():
    url = make_url(database_url())
    if url.host not in ("localhost", "127.0.0.1") or url.port != 5434 or url.database != "ordix" or url.username != "ordix":
        raise RuntimeError("Backup is restricted to the local ORDIX Compose database")


def docker(*args, **kwargs):
    return subprocess.run(["docker", "compose", "exec", "-T", "db", *args],
                          cwd=ROOT, check=True, **kwargs)


def create_backup():
    require_local()
    router = storage_router()
    root = ROOT / ".local" / "backups"
    root.mkdir(parents=True, exist_ok=True)
    name = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid4().hex[:8]
    partial = root / (name + ".partial")
    partial.mkdir()
    # Export one PostgreSQL snapshot for both the manifest and pg_dump. Immutable
    # objects are not removed by the application, so snapshot references stay readable.
    with get_engine().connect().execution_options(isolation_level="REPEATABLE READ") as c:
        with c.begin():
            c.execute(text("SET TRANSACTION READ ONLY"))
            revision = c.execute(text("SELECT version_num FROM alembic_version")).scalars().all()
            if frozenset(revision) != expected_migration_heads():
                raise RuntimeError("Migrate database before backup")
            snapshot = c.execute(text("SELECT pg_export_snapshot()")).scalar_one()
            records = rows(c)
            dump = partial / "database.dump"
            with dump.open("xb") as output:
                docker("pg_dump", "-U", "ordix", "-d", "ordix", "--format=custom",
                       "--no-owner", "--no-privileges", "--snapshot=" + snapshot, stdout=output)
            for row in records:
                path = object_path(partial, row["organization_id"], row["object_id"])
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(checked_bytes(router, row))
    manifest = {"format": 1, "revisions": revision, "database_sha256": digest(dump), "objects": records}
    (partial / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    verify_backup(partial)
    final = root / name
    partial.rename(final)
    print(f"Verified backup files: {final} ({len(records)} objects)")
    return final


def verify_backup(root):
    root = Path(root)
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    if manifest["format"] != 1 or digest(root / "database.dump") != manifest["database_sha256"]:
        raise ValueError("Invalid backup or database checksum")
    seen = set()
    for row in manifest["objects"]:
        org, obj = row["organization_id"], row["object_id"]
        path = object_path(root, org, obj)
        if (org, obj) in seen or not 0 < row["size_bytes"] <= MAX_OBJECT_BYTES:
            raise ValueError("Invalid backup manifest")
        seen.add((org, obj))
        if path.stat().st_size != row["size_bytes"] or digest(path) != row["sha256"]:
            raise ValueError("Backup object checksum mismatch")
    return manifest


def restore_drill(root):
    """Restore DB into a new scratch database; never overwrite the application DB."""
    require_local()
    root = Path(root)
    manifest = verify_backup(root)
    scratch = "ordix_restore_test_" + uuid4().hex[:16]
    docker("createdb", "-U", "ordix", scratch)
    try:
        with (root / "database.dump").open("rb") as source:
            docker("pg_restore", "-U", "ordix", "-d", scratch, "--exit-on-error",
                   "--no-owner", "--no-privileges", stdin=source)
        result = docker("psql", "-X", "-U", "ordix", "-d", scratch, "-At", "-v", "ON_ERROR_STOP=1",
                        "-c", "SELECT coalesce(json_agg(v ORDER BY organization_id,object_id),'[]'::json) "
                              "FROM (SELECT organization_id,object_id,storage_backend,size_bytes,sha256 FROM document_versions) v",
                        stdout=subprocess.PIPE)
        restored = json.loads(result.stdout)
        if restored != manifest["objects"]:
            raise ValueError("Restored database differs from backup manifest")
        revision = docker("psql", "-X", "-U", "ordix", "-d", scratch, "-At", "-v", "ON_ERROR_STOP=1",
                          "-c", "SELECT version_num FROM alembic_version", stdout=subprocess.PIPE)
        if sorted(revision.stdout.decode().splitlines()) != sorted(manifest["revisions"]):
            raise ValueError("Restored migration revision mismatch")
        print(f"Restore drill passed: {len(restored)} versions; original database unchanged")
    finally:
        docker("dropdb", "-U", "ordix", scratch)


def local_keys(store):
    if not store.root.exists():
        return
    for folder in store.root.iterdir():
        if not folder.is_dir() or folder.is_symlink():
            continue
        for obj in folder.iterdir():
            if not obj.is_file() or obj.is_symlink():
                continue
            try:
                org, key = str(UUID(folder.name)), str(UUID(obj.name))
                if org == folder.name and key == obj.name:
                    yield org, key
            except ValueError:
                continue


def reconcile():
    require_local()
    router = storage_router()
    with get_engine().connect().execution_options(isolation_level="REPEATABLE READ") as c:
        records = rows(c)
    expected = {(r["storage_backend"], r["organization_id"], r["object_id"]) for r in records}
    failures = []
    for row in records:
        try:
            checked_bytes(router, row)
        except OSError:
            failures.append((row["storage_backend"], row["organization_id"], row["object_id"]))
    actual = set()
    for backend, store in router.stores.items():
        keys = local_keys(store) if backend == "local" else store.keys()
        actual.update((backend, org, obj) for org, obj in keys)
    # Report only. Concurrent uploads and unknown commit outcomes can look orphaned.
    print(json.dumps({"expected_count": len(expected), "missing_or_corrupt": failures,
                      "unreferenced_candidates": sorted(actual - expected)}, indent=2))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["create", "verify", "drill", "reconcile"])
    parser.add_argument("path", nargs="?", type=Path)
    args = parser.parse_args()
    if args.action in ("verify", "drill") and args.path is None:
        parser.error("Backup path required")
    if args.action == "create":
        create_backup()
    elif args.action == "verify":
        verify_backup(args.path)
        print("Backup checksums passed")
    elif args.action == "drill":
        restore_drill(args.path)
    else:
        reconcile()


if __name__ == "__main__":
    main()

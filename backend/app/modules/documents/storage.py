from pathlib import Path
from uuid import UUID, uuid4
import os

from .domain import MAX_BYTES


class LocalStorage:
    def __init__(self, root: Path):
        self.root = root.resolve()

    def _path(self, organization_id: str, document_id: str) -> Path:
        # Only canonical, server-issued identifiers become filesystem paths.
        return self.root / str(UUID(organization_id)) / str(UUID(document_id))

    def put(self, organization_id: str, document_id: str, data: bytes) -> None:
        path = self._path(organization_id, document_id)
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = path.with_name(path.name + "." + uuid4().hex + ".tmp")
        try:
            with temp.open("xb") as stream:
                stream.write(data)
                stream.flush()
                os.fsync(stream.fileno())
            # UUIDs are fresh per upload. Never overwrite a known object.
            if path.exists():
                raise FileExistsError(path.name)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)

    def read(self, organization_id: str, document_id: str) -> bytes:
        with self._path(organization_id, document_id).open("rb") as stream:
            data = stream.read(MAX_BYTES + 1)
        if len(data) > MAX_BYTES:
            raise OSError("Stored object exceeds maximum size")
        return data

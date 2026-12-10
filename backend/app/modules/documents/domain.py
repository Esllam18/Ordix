from dataclasses import dataclass
from datetime import datetime
from typing import Protocol
import unicodedata
from .office import DOCX, XLSX, valid_office

MAX_BYTES = 10 * 1024 * 1024
MAX_XLSX_BYTES = 32 * 1024 * 1024
MAX_OBJECT_BYTES = MAX_XLSX_BYTES


def upload_limit(filename: str) -> int:
    return MAX_XLSX_BYTES if filename.lower().endswith('.xlsx') else MAX_BYTES

TYPES = {".pdf": "application/pdf", ".png": "image/png",
         ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".docx": DOCX, ".xlsx": XLSX}


class DocumentDenied(Exception):
    pass


class DocumentMissing(Exception):
    pass


class DocumentInvalid(Exception):
    pass


@dataclass(frozen=True)
class Document:
    id: str
    filename: str
    media_type: str
    size_bytes: int
    sha256: str
    uploaded_by: str
    created_at: datetime
    archived_at: datetime | None = None
    folder_id: str | None = None
    current_version: int = 1


def validate_file(name: str, data: bytes) -> str:
    if (not 1 <= len(name) <= 180 or name != name.strip()
            or name.endswith(".") or any(c in name for c in '/\\<>:"|?*')
            or any(unicodedata.category(c).startswith("C") for c in name)):
        raise DocumentInvalid()
    stem = name.split(".", 1)[0].rstrip().upper()
    if stem in {"CON", "PRN", "AUX", "NUL", *(f"COM{i}" for i in range(1, 10)), *(f"LPT{i}" for i in range(1, 10))}:
        raise DocumentInvalid()
    suffix = "." + name.rsplit(".", 1)[-1].lower() if "." in name else ""
    media_type = TYPES.get(suffix)
    if not media_type or not 0 < len(data) <= upload_limit(name):
        raise DocumentInvalid()
    if media_type in (DOCX, XLSX):
        if not valid_office(data, media_type):
            raise DocumentInvalid()
        return media_type
    valid = {
        "application/pdf": data.startswith(b"%PDF-"),
        "image/png": data.startswith(b"\x89PNG\r\n\x1a\n"),
        "image/jpeg": data.startswith(b"\xff\xd8\xff"),
    }
    if not valid[media_type]:
        raise DocumentInvalid()
    return media_type


class Storage(Protocol):
    def put(self, organization_id: str, document_id: str, data: bytes) -> None: ...
    def read(self, organization_id: str, document_id: str) -> bytes: ...


class DocumentsRepository(Protocol):
    def authorize(self, actor: str, org: str, permission: str) -> None: ...
    def list(self, actor: str, org: str, offset: int, limit: int, *, query: str = '', media: str = '', archived: bool = False, sort: str = 'newest', folder: str | None = None) -> list[Document]: ...
    def set_archived(self, actor: str, org: str, document_id: str, archived: bool) -> Document: ...
    def insert(self, actor: str, org: str, document: Document, data: bytes) -> Document: ...
    def download(self, actor: str, org: str, document_id: str) -> tuple[Document, bytes]: ...

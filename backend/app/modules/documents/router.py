from datetime import datetime
from typing import Literal
from urllib.parse import quote
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from pydantic import BaseModel
from starlette.concurrency import run_in_threadpool

from app.core.database import ROOT, get_engine
from app.modules.identity.domain import User
from app.modules.identity.router import current_user
from .application import DocumentService
from .domain import MAX_BYTES, DocumentDenied, DocumentMissing, DocumentInvalid
from .repository import SqlDocumentsRepository
from .storage import LocalStorage
from .preview import image_preview
from .pdf_preview import pdf_preview

router = APIRouter(prefix="/organizations/{organization_id}/documents", tags=["documents"])
HEADERS = {"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"}


class DocumentResponse(BaseModel):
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


class ArchiveRequest(BaseModel):
    archived: bool


def service():
    return DocumentService(SqlDocumentsRepository(get_engine(), LocalStorage(ROOT / ".local" / "documents")))


def execute(operation):
    try:
        return operation()
    except (DocumentDenied, DocumentMissing):
        raise HTTPException(404, "Document or workspace not accessible", headers=HEADERS) from None
    except DocumentInvalid:
        raise HTTPException(422, "Invalid document operation, file, or limit", headers=HEADERS) from None
    except OSError:
        raise HTTPException(503, "Document storage unavailable", headers=HEADERS) from None


@router.get("", response_model=list[DocumentResponse])
def list_documents(organization_id: UUID, response: Response,
                   offset: int = Query(0, ge=0, le=1000000),
                   limit: int = Query(50, ge=1, le=100),
                   q: str = Query('', max_length=180),
                   media: Literal['', 'application/pdf', 'image/png', 'image/jpeg', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'] = '',
                   archived: bool = False,
                   folder_id: UUID | None = None,
                   root_only: bool = False,
                   sort: Literal['newest', 'oldest', 'name', 'largest'] = 'newest',
                   user: User = Depends(current_user), svc: DocumentService = Depends(service)):
    response.headers.update(HEADERS)
    return execute(lambda: svc.list(user.id, str(organization_id), offset, limit, query=q, media=media, archived=archived, sort=sort, folder=str(folder_id) if folder_id else '' if root_only else None))


@router.post("", response_model=DocumentResponse, status_code=201)
async def upload(organization_id: UUID, request: Request, response: Response,
                 filename: str = Query(min_length=1, max_length=180),
                 folder_id: UUID | None = None,
                 user: User = Depends(current_user), svc: DocumentService = Depends(service)):
    org = str(organization_id)
    await run_in_threadpool(execute, lambda: svc.authorize_upload(user.id, org))
    body = await read_upload_body(request)
    response.headers.update(HEADERS)
    return await run_in_threadpool(execute, lambda: svc.upload(user.id, org, filename, body, str(folder_id) if folder_id else None))


@router.get("/{document_id}/content")
def download(organization_id: UUID, document_id: UUID,
             user: User = Depends(current_user), svc: DocumentService = Depends(service)):
    doc, data = execute(lambda: svc.download(user.id, str(organization_id), str(document_id)))
    return Response(data, media_type="application/octet-stream", headers={
        **HEADERS, "Content-Disposition": "attachment; filename*=UTF-8''" + quote(doc.filename, safe=""),
    })

@router.patch("/{document_id}", response_model=DocumentResponse)
def set_archived(organization_id: UUID, document_id: UUID, body: ArchiveRequest,
                 response: Response, user: User = Depends(current_user),
                 svc: DocumentService = Depends(service)):
    response.headers.update(HEADERS)
    return execute(lambda: svc.set_archived(user.id, str(organization_id), str(document_id), body.archived))

@router.get("/{document_id}/preview")
def preview(organization_id: UUID, document_id: UUID,
            user: User = Depends(current_user), svc: DocumentService = Depends(service)):
    def generate():
        doc, data = svc.download(user.id, str(organization_id), str(document_id))
        if doc.media_type == 'application/pdf':
            return pdf_preview(data)
        return image_preview(data, doc.media_type)
    return Response(execute(generate), media_type="image/jpeg", headers=HEADERS)


async def read_upload_body(request: Request) -> bytes:
    # Raw bounded request; reject oversized streaming bodies even without Content-Length.
    if request.headers.get("content-type", "").split(";")[0].lower() != "application/octet-stream":
        raise HTTPException(415, "Expected binary body", headers=HEADERS)
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > MAX_BYTES:
            raise HTTPException(413, "File exceeds 10 MiB", headers=HEADERS)
        body.extend(chunk)
    return bytes(body)

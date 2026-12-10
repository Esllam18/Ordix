from uuid import UUID
from urllib.parse import quote

from fastapi import APIRouter, Depends, Query, Request, Response
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from app.core.database import get_engine
from app.modules.identity.domain import User
from app.modules.identity.router import current_user
from .library import LibraryRepository
from .storage_config import storage_router
from .router import HEADERS, execute, read_upload_body, upload_slot
from .domain import upload_limit

router = APIRouter(prefix="/organizations/{organization_id}/documents", tags=["document library"])


def library():
    return LibraryRepository(get_engine(), storage_router())


class FolderRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    parent_id: UUID | None = None


class MoveRequest(BaseModel):
    folder_id: UUID | None = None


@router.get("/folders")
def folders(organization_id: UUID, response: Response, user: User = Depends(current_user), repo: LibraryRepository = Depends(library)):
    response.headers.update(HEADERS)
    return execute(lambda: repo.folders(user.id, str(organization_id)))


@router.post("/folders", status_code=201)
def create_folder(organization_id: UUID, body: FolderRequest, response: Response, user: User = Depends(current_user), repo: LibraryRepository = Depends(library)):
    response.headers.update(HEADERS)
    return execute(lambda: repo.create_folder(user.id, str(organization_id), body.name, str(body.parent_id) if body.parent_id else None))


@router.patch("/{document_id}/folder", status_code=204)
def move(organization_id: UUID, document_id: UUID, body: MoveRequest, user: User = Depends(current_user), repo: LibraryRepository = Depends(library)):
    execute(lambda: repo.move(user.id, str(organization_id), str(document_id), str(body.folder_id) if body.folder_id else None))
    return Response(status_code=204, headers=HEADERS)


@router.get("/{document_id}/versions")
def versions(organization_id: UUID, document_id: UUID, response: Response, user: User = Depends(current_user), repo: LibraryRepository = Depends(library)):
    response.headers.update(HEADERS)
    return execute(lambda: repo.versions(user.id, str(organization_id), str(document_id)))


@router.post("/{document_id}/versions", status_code=201)
async def add_version(organization_id: UUID, document_id: UUID, request: Request, response: Response,
                      filename: str = Query(min_length=1, max_length=180), user: User = Depends(current_user),
                      repo: LibraryRepository = Depends(library)):
    org = str(organization_id)
    await run_in_threadpool(execute, lambda: repo.authorize(user.id, org, "documents.upload"))
    async with upload_slot():
        data = await read_upload_body(request, upload_limit(filename))
        response.headers.update(HEADERS)
        number = await run_in_threadpool(execute, lambda: repo.add_version(user.id, org, str(document_id), filename, data))
        return {"number": number}


@router.get("/{document_id}/versions/{number}/content")
def version_content(organization_id: UUID, document_id: UUID, number: int,
                    user: User = Depends(current_user), repo: LibraryRepository = Depends(library)):
    filename, data = execute(lambda: repo.version_content(user.id, str(organization_id), str(document_id), number))
    return Response(data, media_type="application/octet-stream", headers={
        **HEADERS, "Content-Disposition": "attachment; filename*=UTF-8''" + quote(filename, safe=""),
    })

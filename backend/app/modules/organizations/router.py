from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel

from app.core.database import get_engine
from app.modules.identity.domain import User
from app.modules.identity.router import current_user

from .application import WorkspaceNotFound, WorkspaceService
from .repository import SqlWorkspaceRepository

router = APIRouter(prefix="/organizations", tags=["organizations"])


class WorkspaceResponse(BaseModel):
    id: str
    name: str
    role: str


def workspace_service() -> WorkspaceService:
    return WorkspaceService(SqlWorkspaceRepository(get_engine()))


@router.get("", response_model=list[WorkspaceResponse])
def list_workspaces(
    response: Response,
    user: User = Depends(current_user),
    service: WorkspaceService = Depends(workspace_service),
):
    response.headers["Cache-Control"] = "no-store"
    return [WorkspaceResponse(**vars(item)) for item in service.list_workspaces(user.id)]


@router.get("/{organization_id}", response_model=WorkspaceResponse)
def select_workspace(
    organization_id: UUID,
    response: Response,
    user: User = Depends(current_user),
    service: WorkspaceService = Depends(workspace_service),
):
    try:
        item = service.select_workspace(user.id, str(organization_id))
    except WorkspaceNotFound:
        raise HTTPException(404, "Workspace not found", headers={"Cache-Control": "no-store"}) from None
    response.headers["Cache-Control"] = "no-store"
    return WorkspaceResponse(**vars(item))

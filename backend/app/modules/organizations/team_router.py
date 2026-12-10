from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import BaseModel, Field

from app.core.database import get_engine
from app.modules.identity.router import current_user
from app.modules.identity.domain import User
from .team_application import TeamService
from .team_repository import SqlTeamRepository
from .team_domain import TeamDenied, TeamConflict, TeamMissing, TeamInvalid

router = APIRouter(prefix="/organizations/{organization_id}", tags=["team"])


def team_service():
    return TeamService(SqlTeamRepository(get_engine()))


class AddMember(BaseModel):
    email: str = Field(min_length=1, max_length=254)


class SetActive(BaseModel):
    active: bool


class MemberResponse(BaseModel):
    id: str
    email: str
    display_name: str
    role: str
    active: bool


class AuditResponse(BaseModel):
    id: str
    actor_id: str
    target_id: str
    action: str
    created_at: str
    actor_name: str | None = None
    target_name: str | None = None


def execute(response, operation):
    response.headers["Cache-Control"] = "no-store"
    try:
        return operation()
    except TeamDenied:
        raise HTTPException(404, "Workspace not accessible", headers={"Cache-Control": "no-store"}) from None
    except TeamMissing:
        raise HTTPException(404, "Account or membership not found", headers={"Cache-Control": "no-store"}) from None
    except TeamConflict:
        raise HTTPException(409, "Membership operation not allowed", headers={"Cache-Control": "no-store"}) from None
    except TeamInvalid:
        raise HTTPException(422, "Invalid email", headers={"Cache-Control": "no-store"}) from None


@router.get("/members", response_model=list[MemberResponse])
def members(organization_id: UUID, response: Response, offset: int = Query(0, ge=0, le=1000000),
            limit: int = Query(50, ge=1, le=100), user: User = Depends(current_user),
            service: TeamService = Depends(team_service)):
    return execute(response, lambda: service.members(user.id, str(organization_id), offset, limit))


@router.post("/members", response_model=MemberResponse, status_code=201)
def add(organization_id: UUID, body: AddMember, response: Response, user: User = Depends(current_user),
        service: TeamService = Depends(team_service)):
    return execute(response, lambda: service.add(user.id, str(organization_id), body.email))


@router.patch("/members/{target_id}", response_model=MemberResponse)
def set_active(organization_id: UUID, target_id: UUID, body: SetActive, response: Response,
               user: User = Depends(current_user), service: TeamService = Depends(team_service)):
    return execute(response, lambda: service.set_active(user.id, str(organization_id), str(target_id), body.active))


@router.get("/audit", response_model=list[AuditResponse])
def audit(organization_id: UUID, response: Response, offset: int = Query(0, ge=0, le=1000000),
          limit: int = Query(50, ge=1, le=100), user: User = Depends(current_user),
          service: TeamService = Depends(team_service)):
    return execute(response, lambda: service.audit(user.id, str(organization_id), offset, limit))

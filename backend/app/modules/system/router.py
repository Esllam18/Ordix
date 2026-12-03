from fastapi import APIRouter, Depends, Response
from pydantic import BaseModel

from app.core.database import database_ready

router = APIRouter(tags=["system"])


class HealthResponse(BaseModel):
    status: str


@router.get("/health", response_model=HealthResponse)
def health() -> HealthResponse:
    return HealthResponse(status="ok")


@router.get("/readiness", response_model=HealthResponse,
            responses={503: {"model": HealthResponse}})
def readiness(response: Response, ready: bool = Depends(database_ready)) -> HealthResponse:
    if not ready:
        response.status_code = 503
    return HealthResponse(status="ok" if ready else "unavailable")

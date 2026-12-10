from fastapi import APIRouter, Depends, HTTPException, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.core.database import get_engine
from .application import IdentityService, InvalidCredentials
from .domain import User
from .repository import SqlIdentityRepository

router = APIRouter(prefix="/auth", tags=["identity"])
bearer = HTTPBearer(auto_error=False)


def identity_service() -> IdentityService:
    return IdentityService(SqlIdentityRepository(get_engine()))


def token_from_header(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)) -> str:
    if credentials is None or not 1 <= len(credentials.credentials) <= 128:
        raise unauthorized()
    return credentials.credentials


def unauthorized() -> HTTPException:
    return HTTPException(401, "Invalid credentials or session", headers={"WWW-Authenticate": "Bearer", "Cache-Control": "no-store"})


class LoginRequest(BaseModel):
    email: str = Field(min_length=1, max_length=254)
    password: str = Field(min_length=1, max_length=256)


class PublicUser(BaseModel):
    id: str
    email: str
    display_name: str


class LoginResponse(BaseModel):
    access_token: str
    user: PublicUser


def public_user(user: User) -> PublicUser:
    return PublicUser(id=user.id, email=user.email, display_name=user.display_name)


@router.post("/login", response_model=LoginResponse)
def login(body: LoginRequest, response: Response, service: IdentityService = Depends(identity_service)):
    try:
        token, user = service.login(body.email, body.password)
    except InvalidCredentials:
        raise unauthorized() from None
    response.headers["Cache-Control"] = "no-store"
    return LoginResponse(access_token=token, user=public_user(user))


def current_user(token: str = Depends(token_from_header), service: IdentityService = Depends(identity_service)) -> User:
    try:
        return service.authenticate(token)
    except InvalidCredentials:
        raise unauthorized() from None


@router.get("/me", response_model=PublicUser)
def me(response: Response, user: User = Depends(current_user)):
    response.headers["Cache-Control"] = "no-store"
    return public_user(user)


@router.post("/logout", status_code=204)
def logout(token: str = Depends(token_from_header), service: IdentityService = Depends(identity_service)):
    service.logout(token)
    return Response(status_code=204, headers={"Cache-Control": "no-store"})

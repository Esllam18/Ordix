import hmac

from fastapi import APIRouter, Depends, Request, Response, HTTPException
from fastapi.responses import RedirectResponse
from google.auth.exceptions import GoogleAuthError
import httpx

from app.core.database import get_engine
from .application import IdentityService, InvalidAccount, InvalidCredentials
from .google_oidc import (
    WEB_ORIGIN, attempts, handoffs, exchange_google, google_config, start_google,
)
from .google_repository import AccountConflict, GoogleAccountRepository
from .router import LoginResponse, identity_service, public_user, unauthorized

router = APIRouter(prefix="/auth/google", tags=["identity"])
PATH = "/api/v1/auth/google"
STATE_COOKIE = "ordix_google_state"
HANDOFF_COOKIE = "ordix_google_handoff"
HEADERS = {"Cache-Control": "no-store", "Referrer-Policy": "no-referrer"}


def account_repository() -> GoogleAccountRepository:
    return GoogleAccountRepository(get_engine())


def back(status: str) -> RedirectResponse:
    return RedirectResponse(WEB_ORIGIN + "/?google=" + status, status_code=303, headers=HEADERS)


def cookie(response: Response, key: str, value: str, ttl: int) -> None:
    # Loopback HTTP only. Production requires HTTPS and Secure cookies.
    response.set_cookie(key, value, max_age=ttl, httponly=True, samesite="lax", path=PATH)


@router.get("/start")
def start():
    config = google_config()
    if config is None:
        return back("unconfigured")
    try:
        state, url = start_google(config)
    except RuntimeError:
        return back("failed")
    response = RedirectResponse(url, status_code=303, headers=HEADERS)
    cookie(response, STATE_COOKIE, state, 600)
    response.delete_cookie(HANDOFF_COOKIE, path=PATH)
    return response


@router.get("/callback")
def callback(request: Request, state: str = "", code: str = "", error: str = ""):
    response = back("failed")
    browser_state = request.cookies.get(STATE_COOKIE, "")
    if state and len(state) <= 128 and hmac.compare_digest(state, browser_state):
        attempt = attempts.take(state)
        if attempt and not error and code and len(code) <= 4096:
            config = google_config()
            if config:
                try:
                    identity = exchange_google(config, attempt, code)
                    key = handoffs.put(identity)
                    response = back("done")
                    cookie(response, HANDOFF_COOKIE, key, 60)
                except (GoogleAuthError, httpx.HTTPError, ValueError, KeyError, TypeError, InvalidAccount, RuntimeError):
                    pass
    response.delete_cookie(STATE_COOKIE, path=PATH)
    return response


@router.post("/complete", response_model=LoginResponse)
def complete(
    request: Request,
    response: Response,
    accounts: GoogleAccountRepository = Depends(account_repository),
    service: IdentityService = Depends(identity_service),
):
    # CORS alone cannot prevent cross-site POSTs.
    if request.headers.get("origin") != WEB_ORIGIN:
        raise HTTPException(403, "Invalid origin", headers=HEADERS)
    key = request.cookies.get(HANDOFF_COOKIE, "")
    identity = handoffs.take(key) if key and len(key) <= 128 else None
    if identity is None:
        raise unauthorized()
    try:
        user = accounts.resolve(identity)
        token, user = service.issue_session(user)
    except AccountConflict:
        raise HTTPException(409, "Explicit account linking required", headers=HEADERS) from None
    except InvalidCredentials:
        raise unauthorized() from None
    response.delete_cookie(HANDOFF_COOKIE, path=PATH)
    response.headers.update(HEADERS)
    return LoginResponse(access_token=token, user=public_user(user))

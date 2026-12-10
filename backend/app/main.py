from fastapi import FastAPI, Request
from fastapi.exception_handlers import request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from app.modules.system.router import router
from app.modules.identity.router import router as identity_router
from app.modules.identity.google_router import router as google_router
from app.modules.organizations.router import router as organizations_router
from app.modules.organizations.team_router import router as team_router
from app.modules.documents.router import router as documents_router
from app.modules.documents.library_router import router as library_router
from app.modules.contracts.router import router as contracts_router

app = FastAPI(title="Ordix API", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:7357", "http://127.0.0.1:7357"],
    allow_methods=["GET", "POST", "PATCH"],
    allow_credentials=True,
    allow_headers=["Accept", "Authorization", "Content-Type"],
)
app.include_router(router, prefix="/api/v1")

app.include_router(identity_router, prefix="/api/v1")
app.include_router(google_router, prefix="/api/v1")
app.include_router(organizations_router, prefix="/api/v1")
app.include_router(team_router, prefix="/api/v1")
app.include_router(documents_router, prefix="/api/v1")
app.include_router(library_router, prefix="/api/v1")
app.include_router(contracts_router, prefix="/api/v1")


@app.exception_handler(RequestValidationError)
async def validation_error(request: Request, exc: RequestValidationError):
    if request.url.path.rstrip("/") == "/api/v1/auth/login":
        return JSONResponse(
            status_code=422,
            content={"detail": "Invalid login input"},
            headers={"Cache-Control": "no-store"},
        )
    return await request_validation_exception_handler(request, exc)

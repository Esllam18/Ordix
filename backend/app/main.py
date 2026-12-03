from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.modules.system.router import router
from app.modules.identity.router import router as identity_router

app = FastAPI(title="Ordix API", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:7357", "http://127.0.0.1:7357"],
    allow_methods=["GET", "POST"],
    allow_headers=["Accept", "Authorization", "Content-Type"],
)
app.include_router(router, prefix="/api/v1")

app.include_router(identity_router, prefix="/api/v1")

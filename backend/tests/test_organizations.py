from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text

from app.main import app
from app.modules.identity.application import InvalidCredentials
from app.modules.identity.domain import User
from app.modules.identity.router import identity_service
from app.modules.organizations.application import WorkspaceService
from app.modules.organizations.repository import SqlWorkspaceRepository
from app.modules.organizations.router import workspace_service

A, B, DISABLED = (str(uuid4()) for _ in range(3))


class Identity:
    def authenticate(self, token):
        if token not in ("alice", "bob"):
            raise InvalidCredentials()
        return User(token, token + "@example.test", token, "unused", True)


@pytest.fixture
def client():
    # Exercise the actual parameterized repository without requiring a real DB.
    # PostgreSQL migration / live connectivity are separate smoke checks.
    from sqlalchemy.pool import StaticPool
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    with engine.begin() as c:
        c.execute(text("CREATE TABLE identity_users (id TEXT PRIMARY KEY, active BOOLEAN)"))
        c.execute(text("CREATE TABLE organizations (id TEXT PRIMARY KEY, name TEXT, active BOOLEAN)"))
        c.execute(text("CREATE TABLE organization_memberships (organization_id TEXT, user_id TEXT, role TEXT, active BOOLEAN)"))
        for user in ["alice", "bob"]:
            c.execute(text("INSERT INTO identity_users VALUES (:user,true)"), {"user": user})
        for org, name in [(A, "Alpha"), (B, "Beta"), (DISABLED, "Hidden")]:
            c.execute(text("INSERT INTO organizations VALUES (:org,:name,true)"), {"org": org, "name": name})
        for org, user, active in [(A, "alice", True), (B, "bob", True), (DISABLED, "alice", False)]:
            c.execute(text("INSERT INTO organization_memberships VALUES (:org,:user,'owner',:active)"),
                      {"org": org, "user": user, "active": active})
    app.dependency_overrides[identity_service] = Identity
    app.dependency_overrides[workspace_service] = lambda: WorkspaceService(SqlWorkspaceRepository(engine))
    try:
        with TestClient(app) as test_client:
            yield test_client
    finally:
        app.dependency_overrides.pop(identity_service, None)
        app.dependency_overrides.pop(workspace_service, None)
        engine.dispose()


def test_requires_valid_session(client):
    assert client.get("/api/v1/organizations").status_code == 401
    assert client.get("/api/v1/organizations", headers={"Authorization": "Bearer expired"}).status_code == 401


def test_membership_boundary(client):
    headers = {"Authorization": "Bearer alice"}
    response = client.get("/api/v1/organizations", headers=headers)
    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"
    assert response.json() == [{"id": A, "name": "Alpha", "role": "owner"}]
    assert client.get(f"/api/v1/organizations/{A}", headers=headers).status_code == 200
    assert client.get(f"/api/v1/organizations/{B}", headers=headers).status_code == 404
    assert client.get(f"/api/v1/organizations/{DISABLED}", headers=headers).status_code == 404
    bob = client.get("/api/v1/organizations", headers={"Authorization": "Bearer bob"})
    assert [item["id"] for item in bob.json()] == [B]

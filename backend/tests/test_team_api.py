from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.modules.identity.application import InvalidCredentials
from app.modules.identity.domain import User
from app.modules.identity.router import identity_service
from app.modules.organizations.team_application import TeamService
from app.modules.organizations.team_domain import TeamDenied, TeamMember, TeamConflict, AuditEvent
from app.modules.organizations.team_router import team_service

ORG, OTHER, TARGET = (str(uuid4()) for _ in range(3))


class Identity:
    def authenticate(self, token):
        if token not in ("owner", "member"):
            raise InvalidCredentials()
        return User(token, token + "@example.test", token, "unused", True)


class Team:
    def __init__(self):
        self.events = []
        self.active = True

    def check(self, actor, org):
        if actor != "owner" or org != ORG:
            raise TeamDenied()

    def members(self, actor, org, offset, limit):
        self.check(actor, org)
        return [TeamMember(TARGET, "test@example.test", "Test", "member", self.active)]

    def add(self, actor, org, email):
        self.check(actor, org)
        if self.events:
            raise TeamConflict()
        self.events.append("member.added")
        return TeamMember(TARGET, email, "Test", "member", True)

    def set_active(self, actor, org, target, active):
        self.check(actor, org)
        if target != TARGET:
            raise TeamConflict()
        self.active = active
        self.events.append("member.enabled" if active else "member.disabled")
        return TeamMember(TARGET, "test@example.test", "Test", "member", active)

    def audit(self, actor, org, offset, limit):
        self.check(actor, org)
        return [AuditEvent(str(uuid4()), actor, TARGET, event, "2026-01-01T00:00:00+00:00") for event in self.events]


@pytest.fixture
def client():
    repo = Team()
    app.dependency_overrides[identity_service] = Identity
    app.dependency_overrides[team_service] = lambda: TeamService(repo)
    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.pop(identity_service, None)
        app.dependency_overrides.pop(team_service, None)


def test_team_transport(client):
    path = f"/api/v1/organizations/{ORG}"
    headers = {"Authorization": "Bearer owner"}
    assert client.get(path + "/members").status_code == 401
    assert client.get(path + "/members", headers={"Authorization": "Bearer member"}).status_code == 404
    assert client.get(f"/api/v1/organizations/{OTHER}/members", headers=headers).status_code == 404
    assert client.post(path + "/members", headers=headers, json={"email": "invalid"}).status_code == 422
    added = client.post(path + "/members", headers=headers, json={"email": "TEST@example.test"})
    assert added.status_code == 201
    assert added.json()["email"] == "test@example.test"
    assert client.post(path + "/members", headers=headers, json={"email": "test@example.test"}).status_code == 409
    changed = client.patch(path + f"/members/{TARGET}", headers=headers, json={"active": False})
    assert changed.status_code == 200 and changed.json()["active"] is False
    assert client.get(path + "/members?limit=101", headers=headers).status_code == 422
    assert [e["action"] for e in client.get(path + "/audit", headers=headers).json()] == ["member.added", "member.disabled"]

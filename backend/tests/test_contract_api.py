from uuid import uuid4
from fastapi.testclient import TestClient
from app.main import app
from app.modules.contracts.router import repository
from app.modules.identity.router import identity_service
from app.modules.identity.application import InvalidCredentials
from app.modules.identity.domain import User
from app.modules.organizations.team_domain import TeamDenied, TeamMissing, TeamConflict

ORG, OTHER, SCOPE = [str(uuid4()) for _ in range(3)]


class Identity:
    def authenticate(self, token):
        if token not in ("owner", "member"):
            raise InvalidCredentials()
        return User(token, token + "@example.test", token, "unused", True)


class Repo:
    def __init__(self):
        self.adopted = False
        self.saved = []

    def check(self, actor, org):
        if actor != "owner" or org != ORG:
            raise TeamDenied()

    def reference(self, actor, org):
        self.check(actor, org)
        return [{"code": "CAIRO", "adopted_id": SCOPE if self.adopted else None}]

    def adopt(self, actor, org, code):
        self.check(actor, org)
        if code not in (None, "CAIRO"):
            raise TeamMissing()
        count = int(not self.adopted)
        self.adopted = True
        return {"added": count}

    def scopes(self, actor, org, offset, limit):
        self.check(actor, org)
        return [{"id": SCOPE, "name_ar": "القاهرة", "active": True}] if self.adopted else []

    def create_contract(self, actor, org, body):
        self.check(actor, org)
        if str(body.scope_id) != SCOPE or not self.adopted:
            raise TeamMissing()
        if self.saved:
            raise TeamConflict()
        row = {"contract_number": body.contract_number, "contract_value": format(body.contract_value,"f"), "scope_id": str(body.scope_id)}
        self.saved.append(row)
        return row

    def contracts(self, actor, org, query, scope_id, offset, limit):
        self.check(actor, org)
        return self.saved


def test_scope_to_contract_api():
    repo = Repo()
    app.dependency_overrides[identity_service] = Identity
    app.dependency_overrides[repository] = lambda: repo
    path = f"/api/v1/organizations/{ORG}"
    owner = {"Authorization": "Bearer owner"}
    member = {"Authorization": "Bearer member"}
    payload = {"scope_id": SCOPE, "contract_number": "0007/2026", "contract_value": "1200.1250"}
    try:
        with TestClient(app) as c:
            assert c.get(path + "/scopes").status_code == 401
            assert c.get(path + "/scopes", headers=member).status_code == 404
            assert c.get(f"/api/v1/organizations/{OTHER}/contracts", headers=owner).status_code == 404
            assert c.post(path + "/contracts", headers=owner, json=payload).status_code == 404
            assert c.post(path + "/scopes/adopt", headers=owner).json() == {"added": 1}
            assert c.post(path + "/scopes/adopt", headers=owner).json() == {"added": 0}
            assert c.get(path + "/scopes", headers=owner).json()[0]["id"] == SCOPE
            assert c.post(path + "/contracts", headers=owner, json={**payload,"contract_value":"-1"}).status_code == 422
            created = c.post(path + "/contracts", headers=owner, json=payload)
            assert created.status_code == 201
            assert created.json()["contract_number"] == "0007/2026"
            assert created.json()["contract_value"] == "1200.1250"
            assert c.post(path + "/contracts", headers=owner, json=payload).status_code == 409
            assert c.get(path + "/contracts", headers=owner).json() == [created.json()]
    finally:
        app.dependency_overrides.pop(identity_service, None)
        app.dependency_overrides.pop(repository, None)

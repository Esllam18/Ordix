from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.main import app
from app.modules.identity.application import IdentityService
from app.modules.identity.router import identity_service
from app.modules.identity.security import token_digest


class MemoryIdentity:
    def __init__(self):
        self.users = {}
        self.sessions = {}

    def find_email(self, email):
        return self.users.get(email)

    def create_user(self, user, created_at):
        self.users[user.email] = user

    def create_session(self, token_hash, user_id, expires_at):
        self.sessions[token_hash] = (user_id, expires_at)

    def find_session_user(self, token_hash, now):
        session = self.sessions.get(token_hash)
        if session and session[1] > now:
            return next((u for u in self.users.values() if u.id == session[0]), None)
        return None

    def revoke_session(self, token_hash):
        self.sessions.pop(token_hash, None)


def test_login_expiry_and_revocation():
    repo = MemoryIdentity()
    service = IdentityService(repo)
    password = "synthetic-test-password"
    user = service.register_local("TEST@example.test", "Test", password)
    assert user.password_hash != password
    app.dependency_overrides[identity_service] = lambda: service
    try:
        with TestClient(app) as client:
            assert client.get("/api/v1/auth/me").status_code == 401
            for email, secret in [("test@example.test", "wrong"), ("unknown@example.test", password)]:
                assert client.post("/api/v1/auth/login", json={"email": email, "password": secret}).status_code == 401
            data = client.post("/api/v1/auth/login", json={"email": "test@example.test", "password": password}).json()
            token = data["access_token"]
            assert "password_hash" not in data["user"]
            assert token not in repo.sessions
            assert token_digest(token) in repo.sessions
            headers = {"Authorization": f"Bearer {token}"}
            assert client.get("/api/v1/auth/me", headers=headers).json()["id"] == user.id
            repo.sessions[token_digest(token)] = (user.id, datetime.now(timezone.utc) - timedelta(seconds=1))
            assert client.get("/api/v1/auth/me", headers=headers).status_code == 401
            data = client.post("/api/v1/auth/login", json={"email": user.email, "password": password}).json()
            headers = {"Authorization": f"Bearer {data['access_token']}"}
            assert client.post("/api/v1/auth/logout", headers=headers).status_code == 204
            assert client.get("/api/v1/auth/me", headers=headers).status_code == 401
    finally:
        app.dependency_overrides.pop(identity_service, None)

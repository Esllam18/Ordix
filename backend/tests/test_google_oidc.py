from urllib.parse import parse_qs, urlparse

import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.modules.identity import google_router
from app.modules.identity.application import IdentityService
from app.modules.identity.domain import User
from app.modules.identity.google_oidc import (
    GoogleConfig, GoogleIdentity, OneTimeStore, validated_identity,
)
from app.modules.identity.google_repository import AccountConflict
from app.modules.identity.router import identity_service

CONFIG = GoogleConfig("test-client", "test-secret")
ORIGIN = "http://localhost:7357"
PREFIX = "/api/v1/auth/google"


def test_claim_checks_and_one_time_store():
    claims = {"nonce": "expected", "email_verified": True, "sub": "stable-sub", "email": "TEST@example.test"}
    assert validated_identity(claims, "expected").email == "test@example.test"
    for bad in [{**claims, "nonce": "wrong"}, {**claims, "email_verified": False}]:
        with pytest.raises(ValueError):
            validated_identity(bad, "expected")
    store = OneTimeStore(60)
    key = store.put("value")
    assert store.take(key) == "value"
    assert store.take(key) is None


class Accounts:
    conflict = False

    def resolve(self, identity):
        if self.conflict:
            raise AccountConflict()
        return User("local-id", identity.email, identity.name, "google-only", True)


class Sessions:
    def __init__(self):
        self.tokens = {}

    def create_session(self, token_hash, user_id, expires_at):
        self.tokens[token_hash] = user_id


@pytest.mark.parametrize("conflict", [False, True])
def test_browser_bound_google_flow(monkeypatch, conflict):
    accounts = Accounts()
    accounts.conflict = conflict
    sessions = Sessions()
    monkeypatch.setattr(google_router, "google_config", lambda: CONFIG)
    monkeypatch.setattr(google_router, "exchange_google", lambda config, attempt, code: GoogleIdentity("sub", "test@example.test", "Test"))
    app.dependency_overrides[google_router.account_repository] = lambda: accounts
    app.dependency_overrides[identity_service] = lambda: IdentityService(sessions)
    try:
        with TestClient(app, base_url="http://localhost:8010", follow_redirects=False) as client:
            start = client.get(PREFIX + "/start")
            params = parse_qs(urlparse(start.headers["location"]).query)
            assert params["scope"] == ["openid email profile"]
            assert params["code_challenge_method"] == ["S256"]
            assert "test-secret" not in start.headers["location"]
            state = params["state"][0]
            with TestClient(app, base_url="http://localhost:8010", follow_redirects=False) as other:
                assert other.get(PREFIX + "/callback", params={"state": state, "code": "test"}).headers["location"].endswith("google=failed")
            callback = client.get(PREFIX + "/callback", params={"state": state, "code": "test"})
            assert callback.headers["location"] == ORIGIN + "/?google=done"
            assert client.post(PREFIX + "/complete", headers={"Origin": "https://evil.example"}).status_code == 403
            result = client.post(PREFIX + "/complete", headers={"Origin": ORIGIN})
            assert result.status_code == (409 if conflict else 200)
            if not conflict:
                assert result.json()["user"]["id"] == "local-id"
                assert result.json()["access_token"] not in sessions.tokens
            assert client.post(PREFIX + "/complete", headers={"Origin": ORIGIN}).status_code == 401
    finally:
        app.dependency_overrides.pop(google_router.account_repository, None)
        app.dependency_overrides.pop(identity_service, None)


def test_missing_google_configuration(monkeypatch):
    monkeypatch.setattr(google_router, "google_config", lambda: None)
    with TestClient(app, follow_redirects=False) as client:
        assert client.get(PREFIX + "/start").headers["location"].endswith("google=unconfigured")

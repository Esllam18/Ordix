from fastapi.testclient import TestClient

from app.main import app
from app.modules.identity.router import identity_service


def test_login_validation_does_not_echo_password():
    secret = "x" * 257
    app.dependency_overrides[identity_service] = lambda: object()
    try:
        with TestClient(app) as client:
            response = client.post("/api/v1/auth/login", json={"email": "test@example.test", "password": secret})
    finally:
        app.dependency_overrides.pop(identity_service, None)
    assert response.status_code == 422
    assert secret not in response.text
    assert response.headers["cache-control"] == "no-store"


def test_browser_login_preflight():
    with TestClient(app) as client:
        response = client.options("/api/v1/auth/login", headers={
            "Origin": "http://localhost:7357",
            "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "content-type,authorization",
        })
    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "http://localhost:7357"

from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


def test_health():
    response = client.get("/api/v1/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_development_browser_origin():
    response = client.get(
        "/api/v1/health", headers={"Origin": "http://localhost:7357"}
    )
    assert response.headers["access-control-allow-origin"] == "http://localhost:7357"


def test_unknown_origin_not_allowed():
    response = client.get(
        "/api/v1/health", headers={"Origin": "https://untrusted.example"}
    )
    assert "access-control-allow-origin" not in response.headers

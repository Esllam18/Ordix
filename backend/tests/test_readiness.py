import pytest
from fastapi.testclient import TestClient

from app.core.database import database_ready
from app.main import app


@pytest.mark.parametrize("ready, status, body", [
    (True, 200, "ok"),
    (False, 503, "unavailable"),
])
def test_readiness(ready, status, body):
    app.dependency_overrides[database_ready] = lambda: ready
    try:
        with TestClient(app) as client:
            response = client.get("/api/v1/readiness")
            assert response.status_code == status
            assert response.json() == {"status": body}
    finally:
        app.dependency_overrides.pop(database_ready, None)

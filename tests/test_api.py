from fastapi.testclient import TestClient

from open_terminal.main import app


def test_health_is_public():
    with TestClient(app) as client:
        response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_config_is_public_and_reports_features():
    with TestClient(app) as client:
        response = client.get("/api/config")

    assert response.status_code == 200
    assert set(response.json()["features"]) == {
        "terminal",
        "notebooks",
        "system",
        "git",
        "events",
        "agents",
        "browser",
        "desktop",
    }


def test_system_prompt_requires_api_key():
    with TestClient(app) as client:
        missing = client.get("/system")
        invalid = client.get(
            "/system", headers={"Authorization": "Bearer wrong-key"}
        )
        valid = client.get(
            "/system",
            headers={"Authorization": "Bearer open-terminal-test-key"},
        )

    assert missing.status_code == 401
    assert invalid.status_code == 401
    assert valid.status_code == 200
    assert isinstance(valid.json()["prompt"], str)
    assert valid.json()["prompt"]

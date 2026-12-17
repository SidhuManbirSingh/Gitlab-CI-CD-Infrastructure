from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    data = response.json()
    assert data["service"] == "sample-api"
    assert data["status"] == "running"


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_metrics():
    client.get("/health")
    response = client.get("/metrics")
    assert response.status_code == 200
    assert "http_requests_total" in response.text
    assert "http_request_duration_seconds" in response.text


def test_list_and_create_items():
    initial = client.get("/api/items")
    assert initial.status_code == 200
    initial_count = len(initial.json())

    created = client.post(
        "/api/items",
        json={"name": "prometheus", "description": "Metrics scraper"},
    )
    assert created.status_code == 201
    body = created.json()
    assert body["name"] == "prometheus"
    assert body["id"] == initial_count + 1

    updated = client.get("/api/items")
    assert len(updated.json()) == initial_count + 1

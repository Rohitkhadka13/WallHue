from tests.helpers import (
    DEFAULT_PASSWORD,
    auth_headers,
    create_project,
    signup,
    upload_mask,
)


def test_global_ip_rate_limit(client, monkeypatch):
    monkeypatch.setattr("app.services.rate_limit.GLOBAL_RATE_LIMIT", 2)

    assert client.get("/api/textures").status_code == 200
    assert client.get("/api/textures").status_code == 200

    limited = client.get("/api/textures")
    assert limited.status_code == 429
    assert limited.json()["detail"].startswith("Too many requests")
    assert int(limited.headers["retry-after"]) >= 1
    assert limited.headers["x-ratelimit-limit"] == "2"


def test_login_email_rate_limit(client, monkeypatch):
    monkeypatch.setattr("app.routers.auth.LOGIN_EMAIL_RATE_LIMIT", 2)
    monkeypatch.setattr("app.routers.auth.LOGIN_RATE_LIMIT", 100)
    signup(client, email="user@example.com")

    for _ in range(2):
        response = client.post(
            "/api/auth/login",
            json={"email": "user@example.com", "password": "WrongPassword123!"},
        )
        assert response.status_code == 401

    limited = client.post(
        "/api/auth/login",
        json={"email": "user@example.com", "password": DEFAULT_PASSWORD},
    )
    assert limited.status_code == 429
    assert limited.headers["retry-after"]


def test_per_user_project_creation_rate_limit(client, monkeypatch):
    monkeypatch.setattr("app.routers.projects.PROJECT_CREATE_RATE_LIMIT", 2)
    auth = signup(client)
    headers = auth_headers(auth)

    create_project(client, headers)
    create_project(client, headers)

    limited = client.post(
        "/api/projects",
        files={"photo": ("room.jpg", b"not read", "image/jpeg")},
        headers=headers,
    )
    assert limited.status_code == 429
    assert limited.headers["retry-after"]


def test_per_user_render_rate_limit(client, monkeypatch):
    monkeypatch.setattr("app.routers.renders.RENDER_RATE_LIMIT", 1)
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    upload_mask(client, project["id"], headers)

    first = client.post(
        f"/api/projects/{project['id']}/renders",
        json={"kind": "color", "color": "#3366CC"},
        headers=headers,
    )
    assert first.status_code == 201

    limited = client.post(
        f"/api/projects/{project['id']}/renders",
        json={"kind": "color", "color": "#3366CC"},
        headers=headers,
    )
    assert limited.status_code == 429
    assert limited.headers["retry-after"]

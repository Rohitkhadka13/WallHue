import stat
from datetime import timedelta
from uuid import uuid4

import pytest
from fastapi import FastAPI, HTTPException, Request
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError
from sqlmodel import Session, select

from app.config import DATA_DIR, MEDIA_DIR
from app.db import engine
from app.models import RefreshToken, Render, utcnow
from app.routers.media import _safe_media_path
from app.services.security import cleanup_refresh_tokens, rotate_refresh_token
from tests.helpers import (
    auth_headers,
    create_project,
    jpeg,
    png,
    signup,
    upload_mask,
)


def test_media_path_traversal_is_blocked(client):
    owner = signup(client, email="owner@example.com")
    other = signup(client, email="other@example.com")
    owner_headers = auth_headers(owner)
    other_headers = auth_headers(other)

    owner_project = create_project(client, owner_headers)
    other_project = create_project(client, other_headers)

    # httpx keeps encoded dot segments, so the route receives a real "../".
    traversal = (
        f"/api/media/projects/{owner_project['id']}/"
        f"%2e%2e/{other_project['id']}/photo.jpg"
    )
    assert client.get(traversal, headers=owner_headers).status_code == 404
    assert (
        client.get(other_project["photo_url"], headers=owner_headers).status_code == 404
    )


def test_safe_media_path_rejects_dot_segments(client):
    auth = signup(client)
    project = create_project(client, auth_headers(auth))

    with pytest.raises(HTTPException):
        _safe_media_path(
            project["id"],
            f"projects/{project['id']}/../{project['id']}/photo.jpg",
        )
    with pytest.raises(HTTPException):
        _safe_media_path(project["id"], f"projects/{project['id']}\\photo.jpg")


def test_oversized_photo_pixels_are_rejected(client, monkeypatch):
    monkeypatch.setattr("app.services.storage.MAX_INPUT_PIXELS", 1_000)
    auth = signup(client)

    response = client.post(
        "/api/projects",
        files={"photo": ("room.jpg", jpeg(), "image/jpeg")},
        headers=auth_headers(auth),
    )
    assert response.status_code == 422
    assert "too large" in response.json()["detail"].lower()


def test_oversized_mask_pixels_are_rejected(client, monkeypatch):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)

    monkeypatch.setattr("app.services.storage.MAX_INPUT_PIXELS", 1_000)
    response = client.post(
        f"/api/projects/{project['id']}/mask",
        files={"mask": ("mask.png", png(), "image/png")},
        headers=headers,
    )
    assert response.status_code == 422
    assert "too large" in response.json()["detail"].lower()


def test_oversized_upload_is_rejected(client, monkeypatch):
    monkeypatch.setattr("app.routers.projects.MAX_UPLOAD_BYTES", 100)
    auth = signup(client)

    response = client.post(
        "/api/projects",
        files={"photo": ("room.jpg", jpeg(), "image/jpeg")},
        headers=auth_headers(auth),
    )
    assert response.status_code == 413
    assert "too large" in response.json()["detail"].lower()


def test_body_size_limit_middleware():
    from app.middleware import BodySizeLimitMiddleware

    app = FastAPI()
    app.add_middleware(BodySizeLimitMiddleware, max_bytes=10)

    @app.post("/echo")
    async def echo(request: Request):
        return {"size": len(await request.body())}

    with TestClient(app) as test_client:
        assert test_client.post("/echo", content=b"x" * 10).status_code == 200
        rejected = test_client.post("/echo", content=b"x" * 11)
        assert rejected.status_code == 413
        assert rejected.json()["detail"] == "Request body is too large"


def test_security_headers_are_present(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.headers["x-content-type-options"] == "nosniff"
    assert response.headers["x-frame-options"] == "DENY"
    assert response.headers["referrer-policy"] == "no-referrer"
    assert "frame-ancestors 'none'" in response.headers["content-security-policy"]
    assert "strict-transport-security" not in response.headers


def test_render_failure_does_not_leak_internal_details(client, monkeypatch):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    upload_mask(client, project["id"], headers)

    def explode(*args, **kwargs):
        raise RuntimeError("secret /etc/passwd")

    monkeypatch.setattr("app.routers.renders.storage.save_render", explode)
    response = client.post(
        f"/api/projects/{project['id']}/renders",
        json={"kind": "color", "color": "#3366CC"},
        headers=headers,
    )
    assert response.status_code == 500
    assert response.json()["detail"] == "Render failed. Please try again."
    assert "secret" not in response.text
    assert "/etc/passwd" not in response.text

    detail = client.get(f"/api/projects/{project['id']}", headers=headers).json()
    assert detail["renders"][0]["status"] == "failed"
    assert detail["renders"][0]["error"] == "Render failed"


def test_old_render_errors_are_sanitized(client):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)

    with Session(engine) as session:
        session.add(
            Render(
                id=uuid4().hex,
                project_id=project["id"],
                kind="color",
                params_json='{"kind":"color","color":"#3366CC"}',
                status="failed",
                error="secret /etc/passwd",
                completed_at=utcnow(),
            )
        )
        session.commit()

    detail = client.get(f"/api/projects/{project['id']}", headers=headers).json()
    assert detail["renders"][0]["error"] == "Render failed"


def test_mask_upload_rate_limit(client, monkeypatch):
    monkeypatch.setattr("app.routers.projects.MASK_UPLOAD_RATE_LIMIT", 1)
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)

    upload_mask(client, project["id"], headers)
    limited = client.post(
        f"/api/projects/{project['id']}/mask",
        files={"mask": ("mask.png", png(), "image/png")},
        headers=headers,
    )
    assert limited.status_code == 429
    assert limited.headers["retry-after"]


def test_cleanup_refresh_tokens(client):
    auth = signup(client)
    user_id = auth["user"]["id"]
    now = utcnow()

    with Session(engine) as session:
        expired = RefreshToken(
            id=uuid4().hex,
            user_id=user_id,
            token_hash=uuid4().hex,
            family_id=uuid4().hex,
            expires_at=now - timedelta(days=30),
        )
        old_revoked = RefreshToken(
            id=uuid4().hex,
            user_id=user_id,
            token_hash=uuid4().hex,
            family_id=uuid4().hex,
            expires_at=now + timedelta(days=30),
            revoked_at=now - timedelta(days=30),
        )
        recent_revoked = RefreshToken(
            id=uuid4().hex,
            user_id=user_id,
            token_hash=uuid4().hex,
            family_id=uuid4().hex,
            expires_at=now + timedelta(days=30),
            revoked_at=now - timedelta(days=1),
        )
        expired_id = expired.id
        old_revoked_id = old_revoked.id
        recent_revoked_id = recent_revoked.id
        session.add_all([expired, old_revoked, recent_revoked])
        session.commit()

        removed = cleanup_refresh_tokens(session, retention_days=7)
        assert removed == 2

        remaining = {token.id for token in session.exec(select(RefreshToken)).all()}
        assert expired_id not in remaining
        assert old_revoked_id not in remaining
        assert recent_revoked_id in remaining


def test_refresh_retries_transient_database_lock(client, monkeypatch):
    auth = signup(client)
    calls = {"count": 0}

    def flaky(session, raw_token, **kwargs):
        calls["count"] += 1
        if calls["count"] < 3:
            raise OperationalError("SELECT 1", {}, Exception("database is locked"))
        return rotate_refresh_token(session, raw_token, **kwargs)

    monkeypatch.setattr("app.routers.auth.rotate_refresh_token", flaky)
    response = client.post(
        "/api/auth/refresh",
        json={"refresh_token": auth["refresh_token"]},
    )
    assert response.status_code == 200, response.text
    assert calls["count"] == 3


def test_refresh_returns_503_when_database_stays_locked(client, monkeypatch):
    auth = signup(client)

    def locked(*args, **kwargs):
        raise OperationalError("SELECT 1", {}, Exception("database is locked"))

    monkeypatch.setattr("app.routers.auth.rotate_refresh_token", locked)
    response = client.post(
        "/api/auth/refresh",
        json={"refresh_token": auth["refresh_token"]},
    )
    assert response.status_code == 503
    assert response.headers["retry-after"] == "1"


def test_private_files_use_restrictive_modes(client):
    auth = signup(client)
    project = create_project(client, auth_headers(auth))

    photo = MEDIA_DIR / "projects" / project["id"] / "photo.jpg"
    assert stat.S_IMODE(photo.stat().st_mode) == 0o600
    assert stat.S_IMODE(photo.parent.stat().st_mode) == 0o700

    database = DATA_DIR / "app.db"
    assert stat.S_IMODE(database.stat().st_mode) == 0o600
    assert stat.S_IMODE(DATA_DIR.stat().st_mode) == 0o700

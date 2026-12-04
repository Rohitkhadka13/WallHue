from datetime import datetime, timedelta, timezone

import jwt
from sqlmodel import Session, select

from app.config import (
    JWT_ALGORITHM,
    JWT_AUDIENCE,
    JWT_ISSUER,
    SECRET_KEY,
)
from app.db import engine
from app.models import User
from tests.helpers import DEFAULT_PASSWORD, auth_headers, login, signup


def test_signup_login_and_me(client):
    auth = signup(client, email="Mixed.Case@Example.com")
    assert auth["token_type"] == "bearer"
    assert auth["access_token"]
    assert auth["refresh_token"].startswith("rt_")
    assert auth["user"]["email"] == "mixed.case@example.com"
    assert auth["user"]["role"] == "user"

    with Session(engine) as session:
        user = session.exec(select(User)).one()
        assert user.password_hash.startswith("$argon2id$")
        assert DEFAULT_PASSWORD not in user.password_hash

    response = client.get("/api/auth/me", headers=auth_headers(auth))
    assert response.status_code == 200
    assert response.json()["email"] == "mixed.case@example.com"

    tokens = login(client, email="MIXED.CASE@example.com")
    assert tokens["user"]["id"] == auth["user"]["id"]


def test_duplicate_signup_is_rejected(client):
    signup(client, email="user@example.com")
    response = client.post(
        "/api/auth/signup",
        json={"email": "USER@example.com", "password": DEFAULT_PASSWORD},
    )
    assert response.status_code == 409


def test_login_failures_are_generic(client):
    signup(client, email="user@example.com")

    wrong_password = client.post(
        "/api/auth/login",
        json={"email": "user@example.com", "password": "WrongPassword123!"},
    )
    assert wrong_password.status_code == 401
    assert wrong_password.json()["detail"] == "Invalid email or password"
    assert wrong_password.headers["www-authenticate"] == "Bearer"

    unknown_email = client.post(
        "/api/auth/login",
        json={"email": "nobody@example.com", "password": DEFAULT_PASSWORD},
    )
    assert unknown_email.status_code == 401
    assert unknown_email.json()["detail"] == "Invalid email or password"


def test_short_password_is_rejected(client):
    password = "short"
    response = client.post(
        "/api/auth/signup",
        json={"email": "user@example.com", "password": password},
    )
    assert response.status_code == 422
    # Validation errors must not echo submitted credentials back to the client.
    assert f'"{password}"' not in response.text
    assert '"input"' not in response.text


def test_me_requires_a_valid_access_token(client):
    assert client.get("/api/auth/me").status_code == 401
    assert (
        client.get(
            "/api/auth/me", headers={"Authorization": "Bearer not-a-token"}
        ).status_code
        == 401
    )

    auth = signup(client)
    now = datetime.now(timezone.utc)
    expired = jwt.encode(
        {
            "sub": auth["user"]["id"],
            "role": "user",
            "type": "access",
            "jti": "expired",
            "iat": int((now - timedelta(hours=1)).timestamp()),
            "exp": int((now - timedelta(minutes=1)).timestamp()),
            "iss": JWT_ISSUER,
            "aud": JWT_AUDIENCE,
        },
        SECRET_KEY,
        algorithm=JWT_ALGORITHM,
    )
    response = client.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {expired}"},
    )
    assert response.status_code == 401


def test_refresh_rotation_and_reuse_detection(client):
    first = signup(client)
    second = login(client)

    response = client.post(
        "/api/auth/refresh",
        json={"refresh_token": first["refresh_token"]},
    )
    assert response.status_code == 200, response.text
    rotated = response.json()
    assert rotated["refresh_token"] != first["refresh_token"]
    assert rotated["access_token"]

    # A rotated token is single-use.
    reused = client.post(
        "/api/auth/refresh",
        json={"refresh_token": first["refresh_token"]},
    )
    assert reused.status_code == 401
    assert "reuse" in reused.json()["detail"].lower()

    # Reuse revokes every active session, including the second login.
    other_session = client.post(
        "/api/auth/refresh",
        json={"refresh_token": second["refresh_token"]},
    )
    assert other_session.status_code == 401


def test_logout_revokes_refresh_token(client):
    auth = signup(client)
    response = client.post(
        "/api/auth/logout",
        json={"refresh_token": auth["refresh_token"]},
    )
    assert response.status_code == 204

    refresh = client.post(
        "/api/auth/refresh",
        json={"refresh_token": auth["refresh_token"]},
    )
    assert refresh.status_code == 401

    # Logging out an unknown token is idempotent and does not leak validity.
    assert (
        client.post(
            "/api/auth/logout",
            json={"refresh_token": "rt_" + "x" * 64},
        ).status_code
        == 204
    )


def test_logout_all_revokes_every_session(client):
    auth = signup(client)
    second = login(client)

    response = client.post("/api/auth/logout-all", headers=auth_headers(auth))
    assert response.status_code == 204

    for token in (auth["refresh_token"], second["refresh_token"]):
        refresh = client.post(
            "/api/auth/refresh",
            json={"refresh_token": token},
        )
        assert refresh.status_code == 401

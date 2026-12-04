import io
from uuid import uuid4

from PIL import Image
from sqlmodel import Session

from app.db import engine
from app.models import User
from app.services.security import hash_password

DEFAULT_PASSWORD = "TestPassword123!"


def signup(
    client,
    email: str = "user@example.com",
    password: str = DEFAULT_PASSWORD,
) -> dict:
    response = client.post(
        "/api/auth/signup",
        json={"email": email, "password": password},
    )
    assert response.status_code == 201, response.text
    return response.json()


def login(
    client,
    email: str = "user@example.com",
    password: str = DEFAULT_PASSWORD,
) -> dict:
    response = client.post(
        "/api/auth/login",
        json={"email": email, "password": password},
    )
    assert response.status_code == 200, response.text
    return response.json()


def auth_headers(auth: dict) -> dict[str, str]:
    return {"Authorization": f"Bearer {auth['access_token']}"}


def create_admin(
    email: str = "admin@example.com",
    password: str = DEFAULT_PASSWORD,
) -> User:
    with Session(engine) as session:
        user = User(
            id=uuid4().hex,
            email=email,
            password_hash=hash_password(password),
            role="admin",
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        return user


def jpeg(size=(96, 72), color=(200, 200, 200)) -> bytes:
    buffer = io.BytesIO()
    Image.new("RGB", size, color).save(buffer, "JPEG")
    return buffer.getvalue()


def png(size=(96, 72), value=255) -> bytes:
    buffer = io.BytesIO()
    Image.new("L", size, value).save(buffer, "PNG")
    return buffer.getvalue()


def create_project(client, headers: dict[str, str]) -> dict:
    response = client.post(
        "/api/projects",
        files={"photo": ("room.jpg", jpeg(), "image/jpeg")},
        headers=headers,
    )
    assert response.status_code == 201, response.text
    return response.json()


def upload_mask(client, project_id: str, headers: dict[str, str]) -> dict:
    response = client.post(
        f"/api/projects/{project_id}/mask",
        files={"mask": ("mask.png", png(), "image/png")},
        headers=headers,
    )
    assert response.status_code == 200, response.text
    return response.json()

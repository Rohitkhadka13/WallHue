from uuid import uuid4

from sqlmodel import Session

from app.db import engine
from app.models import Project
from tests.helpers import (
    auth_headers,
    create_admin,
    create_project,
    login,
    signup,
    upload_mask,
)


def test_projects_are_private_to_their_owner(client):
    owner = signup(client, email="owner@example.com")
    other = signup(client, email="other@example.com")
    owner_headers = auth_headers(owner)
    other_headers = auth_headers(other)

    project = create_project(client, owner_headers)
    project_id = project["id"]
    upload_mask(client, project_id, owner_headers)

    assert (
        client.get(f"/api/projects/{project_id}", headers=other_headers).status_code
        == 404
    )
    assert client.get(project["photo_url"], headers=other_headers).status_code == 404
    assert (
        client.post(
            f"/api/projects/{project_id}/mask",
            files={"mask": ("mask.png", b"not used", "image/png")},
            headers=other_headers,
        ).status_code
        == 404
    )
    assert (
        client.post(
            f"/api/projects/{project_id}/renders",
            json={"kind": "color", "color": "#3366CC"},
            headers=other_headers,
        ).status_code
        == 404
    )
    assert (
        client.delete(f"/api/projects/{project_id}", headers=other_headers).status_code
        == 404
    )

    other_listing = client.get("/api/projects", headers=other_headers).json()
    assert other_listing == []
    owner_listing = client.get("/api/projects", headers=owner_headers).json()
    assert [item["id"] for item in owner_listing] == [project_id]


def test_admin_can_access_all_projects(client):
    create_admin()
    admin = login(client, email="admin@example.com")
    owner = signup(client, email="owner@example.com")
    project = create_project(client, auth_headers(owner))

    admin_headers = auth_headers(admin)
    detail = client.get(f"/api/projects/{project['id']}", headers=admin_headers)
    assert detail.status_code == 200
    assert detail.json()["owner_id"] == owner["user"]["id"]
    assert client.get(project["photo_url"], headers=admin_headers).status_code == 200

    listing = client.get("/api/projects", headers=admin_headers).json()
    assert any(item["id"] == project["id"] for item in listing)


def test_ownerless_projects_are_admin_only(client):
    create_admin()
    admin = login(client, email="admin@example.com")
    user = signup(client, email="user@example.com")

    project = Project(
        id=uuid4().hex,
        owner_id=None,
        photo_path="projects/legacy/photo.jpg",
        thumb_path="projects/legacy/thumb.jpg",
        width=100,
        height=100,
    )
    with Session(engine) as session:
        session.add(project)
        session.commit()
        project_id = project.id

    assert (
        client.get(
            f"/api/projects/{project_id}", headers=auth_headers(user)
        ).status_code
        == 404
    )
    admin_detail = client.get(
        f"/api/projects/{project_id}", headers=auth_headers(admin)
    )
    assert admin_detail.status_code == 200
    assert admin_detail.json()["owner_id"] is None

    assert (
        client.delete(
            f"/api/projects/{project_id}", headers=auth_headers(admin)
        ).status_code
        == 204
    )

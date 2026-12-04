from tests.helpers import (
    auth_headers,
    create_project,
    png,
    signup,
    upload_mask,
)


def test_project_render_flow(client):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    project_id = project["id"]
    assert project["width"] == 96
    assert project["owner_id"] == auth["user"]["id"]
    assert project["mask_url"] is None

    project = upload_mask(client, project_id, headers)
    assert project["mask_url"].startswith("/api/media/")
    assert project["mask_url"].endswith("mask.png")

    response = client.post(
        f"/api/projects/{project_id}/renders",
        json={"kind": "color", "color": "#3366CC"},
        headers=headers,
    )
    assert response.status_code == 201, response.text
    render = response.json()
    assert render["status"] == "done"
    assert render["result_url"].startswith("/api/media/")

    assert client.get(render["result_url"]).status_code == 401
    result = client.get(render["result_url"], headers=headers)
    assert result.status_code == 200
    assert result.headers["content-type"].startswith("image/jpeg")
    assert result.headers["cache-control"] == "private, max-age=300"

    listing = client.get("/api/projects", headers=headers).json()
    assert any(item["id"] == project_id for item in listing)

    detail = client.get(f"/api/projects/{project_id}", headers=headers).json()
    assert len(detail["renders"]) == 1

    assert (
        client.delete(f"/api/projects/{project_id}", headers=headers).status_code == 204
    )
    assert client.get(f"/api/projects/{project_id}", headers=headers).status_code == 404


def test_render_requires_a_mask(client):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    response = client.post(
        f"/api/projects/{project['id']}/renders",
        json={"kind": "color", "color": "#3366CC"},
        headers=headers,
    )
    assert response.status_code == 409


def test_empty_mask_is_rejected(client):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    response = client.post(
        f"/api/projects/{project['id']}/mask",
        files={"mask": ("mask.png", png(value=0), "image/png")},
        headers=headers,
    )
    assert response.status_code == 422


def test_invalid_color_is_rejected(client):
    auth = signup(client)
    headers = auth_headers(auth)
    project = create_project(client, headers)
    upload_mask(client, project["id"], headers)
    response = client.post(
        f"/api/projects/{project['id']}/renders",
        json={"kind": "color", "color": "not-a-color"},
        headers=headers,
    )
    assert response.status_code == 422

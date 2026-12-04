from tests.helpers import (
    DEFAULT_PASSWORD,
    auth_headers,
    create_admin,
    login,
    signup,
)


def test_admin_endpoints_require_admin_role(client):
    user = signup(client)
    response = client.get("/api/admin/users", headers=auth_headers(user))
    assert response.status_code == 403
    assert client.get("/api/admin/stats", headers=auth_headers(user)).status_code == 403


def test_admin_lists_users_and_stats(client):
    create_admin()
    admin = login(client, email="admin@example.com")
    signup(client, email="user@example.com")

    response = client.get("/api/admin/users", headers=auth_headers(admin))
    assert response.status_code == 200
    payload = response.json()
    assert payload["total"] == 2
    assert {item["email"] for item in payload["items"]} == {
        "admin@example.com",
        "user@example.com",
    }

    search = client.get(
        "/api/admin/users?q=USER@example.com",
        headers=auth_headers(admin),
    )
    assert search.status_code == 200
    assert search.json()["total"] == 1

    stats = client.get("/api/admin/stats", headers=auth_headers(admin)).json()
    assert stats == {
        "users": 2,
        "active_users": 2,
        "admins": 1,
        "projects": 0,
        "renders": 0,
    }


def test_admin_promotes_and_deactivates_user(client):
    create_admin()
    admin = login(client, email="admin@example.com")
    user = signup(client, email="user@example.com")

    promote = client.patch(
        f"/api/admin/users/{user['user']['id']}",
        json={"role": "admin"},
        headers=auth_headers(admin),
    )
    assert promote.status_code == 200
    assert promote.json()["role"] == "admin"

    # The role is read from the database, so an existing access token updates too.
    assert client.get("/api/admin/stats", headers=auth_headers(user)).status_code == 200

    deactivate = client.patch(
        f"/api/admin/users/{user['user']['id']}",
        json={"is_active": False},
        headers=auth_headers(admin),
    )
    assert deactivate.status_code == 200
    assert deactivate.json()["is_active"] is False

    assert client.get("/api/auth/me", headers=auth_headers(user)).status_code == 401
    assert (
        client.post(
            "/api/auth/refresh",
            json={"refresh_token": user["refresh_token"]},
        ).status_code
        == 401
    )
    disabled_login = client.post(
        "/api/auth/login",
        json={"email": "user@example.com", "password": DEFAULT_PASSWORD},
    )
    assert disabled_login.status_code == 403


def test_admin_cannot_deactivate_self_or_use_empty_patch(client):
    admin_user = create_admin()
    admin = login(client, email="admin@example.com")
    headers = auth_headers(admin)

    response = client.patch(
        f"/api/admin/users/{admin_user.id}",
        json={"is_active": False},
        headers=headers,
    )
    assert response.status_code == 409

    response = client.patch(
        f"/api/admin/users/{admin_user.id}",
        json={},
        headers=headers,
    )
    assert response.status_code == 422

    assert client.get("/api/admin/users/missing", headers=headers).status_code == 404

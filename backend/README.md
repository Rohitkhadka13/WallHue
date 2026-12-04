# Wallhue — Backend

FastAPI service that stores room photos and wall masks, then renders
luminance-preserving color and texture previews. It also provides accounts,
JWT access tokens, rotating refresh tokens, admin roles, and rate limiting.

## Setup

```bash
cd backend
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
```

## Run

```bash
uvicorn app.main:app --reload --reload-dir app --reload-dir tests \
  --host 0.0.0.0 --port 8000
```

Watching only `app/` and `tests/` avoids reloads when the virtualenv or SQLite
files change.

Open http://localhost:8000/docs for the interactive API.

On first start the app creates `data/app.db`, a few tables, and a random JWT
signing key in `data/secret.key` (mode `0600`). Back up `data/` or set
`AIHD_SECRET_KEY` yourself; rotating the key invalidates all access tokens.

## Authentication

Signup always creates a `user`. Only an admin can promote another account.

```bash
# 1. Create an account
curl -s -X POST http://localhost:8000/api/auth/signup \
  -H 'Content-Type: application/json' \
  -d '{"email":"you@example.com","password":"a-long-password"}'

# 2. Or log in
curl -s -X POST http://localhost:8000/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"you@example.com","password":"a-long-password"}'
```

Both return:

```json
{
  "access_token": "eyJ...",
  "refresh_token": "rt_...",
  "token_type": "bearer",
  "expires_in": 900,
  "refresh_expires_in": 2592000,
  "user": {"id": "...", "email": "...", "role": "user", "is_active": true}
}
```

Send the access token on every protected request:

```bash
curl http://localhost:8000/api/auth/me \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

- **Access token:** JWT HS256, 15 minutes, stateless.
- **Refresh token:** opaque, 30 days, stored only as a SHA-256 digest.
- **Rotation:** each `/api/auth/refresh` call returns a new refresh token and
  revokes the old one. A rotated token presented again is treated as theft and
  revokes every active session for that user.
- **Logout:** `POST /api/auth/logout` with `{"refresh_token": "..."}` revokes one
  session. `POST /api/auth/logout-all` (Bearer auth) revokes every session.
  Already-issued access tokens remain valid until they expire (15 minutes).
- **Roles:** `user` and `admin`. Role and active state are read from the database
  on every request, so promotion/demotion/deactivation takes effect immediately.
- **Media:** project photos, masks, thumbnails, and renders are **not public**.
  They are served by `/api/media/...` and require a Bearer token. A client must
  add the `Authorization` header when loading an image.

Refresh example:

```bash
curl -s -X POST http://localhost:8000/api/auth/refresh \
  -H 'Content-Type: application/json' \
  -d "{\"refresh_token\":\"$REFRESH_TOKEN\"}"
```

The Flutter app signs in against `/api/auth/*`, stores the token pair securely,
and sends the Bearer access token on every protected call, refreshing it as
needed.

### Roles

- Regular users can only list, read, edit, render, and delete their own projects.
- Admins can access every project, including legacy projects with no owner.
- Admin endpoints live under `/api/admin` and require `role=admin`.
- Admins cannot demote or deactivate themselves through the API, and the API
  will not remove the last active admin.

## Rate limits

Limits are per process, in memory, and use a sliding window. If you run multiple
Uvicorn workers, each worker has its own counters; move the store to Redis before
scaling horizontally.

| Scope | Limit |
| --- | --- |
| All `/api` requests, per IP | 240 / minute |
| Signup, per IP | 10 / hour |
| Login, per IP | 10 / minute |
| Login, per email | 5 / minute |
| Refresh/logout, per IP | 30 / minute |
| Logout-all, per user | 10 / minute |
| Project creation, per user | 30 / hour |
| Mask upload, per user | 60 / hour |
| Render creation, per user | 60 / hour |

Rejected requests return `429` with `Retry-After` and `X-RateLimit-*` headers.
IP limits use the socket peer address; do not trust `X-Forwarded-For` until a
trusted reverse proxy is configured.

## Security hardening

- **Private media:** every photo, thumbnail, mask, and render is served by
  `/api/media/...` after an ownership check. The resolved file must stay inside
  that project's directory, so encoded `..` segments and symlinks cannot reach
  another project or the rest of the filesystem.
- **Upload limits:** request bodies are capped before multipart parsing, file
  reads stop at the configured limit, and image headers are checked before
  decoding. A 12 MB upload can no longer expand into an arbitrarily large
  in-memory bitmap.
- **Generic errors:** render failures are logged server-side with a traceback,
  while clients receive `Render failed. Please try again.` Filesystem paths and
  exception text are not returned or stored in the render record. Validation
  errors also omit the submitted `input`, so passwords are not echoed back.
- **Security headers:** responses include `X-Content-Type-Options: nosniff`,
  `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, a restrictive
  `Permissions-Policy`, and a `frame-ancestors` CSP. HSTS is added only when the
  request arrives over HTTPS.
- **File permissions:** `data/` is `0700`; the SQLite database, WAL files,
  secret key, logs, and project media are `0600`. Existing files are tightened
  at startup.
- **Token housekeeping:** expired and revoked refresh-token rows older than
  `AIHD_REFRESH_TOKEN_RETENTION_DAYS` are deleted at startup.
- **SQLite contention:** a transient `database is locked` error during refresh
  is retried; a persistent lock returns `503` with `Retry-After` instead of an
  unhandled server error.

There is no per-user disk quota. Before exposing the API publicly, add a quota
or reverse-proxy storage limit if untrusted users can create many projects.

## Admin CLI

```bash
# Create the first admin. Omit --password to use the hidden prompt.
python -m scripts.manage_user create admin@example.com --admin

python -m scripts.manage_user list
python -m scripts.manage_user promote user@example.com
python -m scripts.manage_user demote admin@example.com
python -m scripts.manage_user deactivate user@example.com
python -m scripts.manage_user activate user@example.com
python -m scripts.manage_user set-password user@example.com
```

Prefer the interactive password prompt; a password passed with `--password`
can end up in shell history. Deactivation and password resets revoke all of that
user's refresh tokens.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `AIHD_SECRET_KEY` | generated in `data/secret.key` | JWT signing key (min 32 chars) |
| `AIHD_ACCESS_TOKEN_TTL_MINUTES` | `15` | access-token lifetime |
| `AIHD_REFRESH_TOKEN_TTL_DAYS` | `30` | refresh-token lifetime |
| `AIHD_REFRESH_TOKEN_RETENTION_DAYS` | `7` | keep revoked/expired token rows for reuse history |
| `AIHD_DATA_DIR` | `backend/data` | SQLite DB and generated secret |
| `AIHD_MEDIA_DIR` | `backend/media` | private project files |
| `AIHD_TEXTURES_DIR` | `backend/assets/textures` | texture tiles + manifest |
| `AIHD_MAX_UPLOAD_BYTES` | `12582912` | photo/mask upload limit (12 MB) |
| `AIHD_MAX_REQUEST_BYTES` | upload + 1 MB | whole HTTP request-body cap |
| `AIHD_MAX_INPUT_PIXELS` | `40000000` | decoded-image pixel cap (40 MP) |
| `AIHD_CORS_ORIGINS` | `*` | comma-separated allowed origins |
| `AIHD_GLOBAL_RATE_LIMIT` | `240` | `/api` requests per IP/window |
| `AIHD_GLOBAL_RATE_LIMIT_WINDOW` | `60` | global window in seconds |
| `AIHD_SIGNUP_RATE_LIMIT` | `10` | signups per IP/window |
| `AIHD_SIGNUP_RATE_LIMIT_WINDOW` | `3600` | signup window in seconds |
| `AIHD_LOGIN_RATE_LIMIT` | `10` | logins per IP/window |
| `AIHD_LOGIN_RATE_LIMIT_WINDOW` | `60` | login window in seconds |
| `AIHD_LOGIN_EMAIL_RATE_LIMIT` | `5` | logins per email/window |
| `AIHD_LOGIN_EMAIL_RATE_LIMIT_WINDOW` | `60` | per-email window in seconds |
| `AIHD_REFRESH_RATE_LIMIT` | `30` | refreshes/logouts per IP/window |
| `AIHD_REFRESH_RATE_LIMIT_WINDOW` | `60` | refresh window in seconds |
| `AIHD_PROJECT_CREATE_RATE_LIMIT` | `30` | projects per user/window |
| `AIHD_PROJECT_CREATE_RATE_LIMIT_WINDOW` | `3600` | project window in seconds |
| `AIHD_MASK_UPLOAD_RATE_LIMIT` | `60` | mask uploads per user/window |
| `AIHD_MASK_UPLOAD_RATE_LIMIT_WINDOW` | `3600` | mask window in seconds |
| `AIHD_RENDER_RATE_LIMIT` | `60` | renders per user/window |
| `AIHD_RENDER_RATE_LIMIT_WINDOW` | `3600` | render window in seconds |

Use HTTPS in production. Bearer tokens and passwords must not travel over plain
HTTP outside local development. Set `AIHD_CORS_ORIGINS` to the exact web origins
you use; the `*` default is for local development. Run behind a reverse proxy
that also enforces a body-size limit, and do not enable `--proxy-headers` unless
the proxy is trusted.

## Database

SQLite tables are created on startup. There is one small automatic migration:
an existing `project` table gets a nullable `owner_id` column. Existing projects
are left without an owner and are therefore visible only to admins. New projects
are owned by their creator.

For anything beyond a single-instance deployment, move to PostgreSQL and use
Alembic migrations instead of this lightweight startup migration.

## API

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/health` | public | liveness check |
| POST | `/api/auth/signup` | public | create a `user` account |
| POST | `/api/auth/login` | public | email + password login |
| POST | `/api/auth/refresh` | refresh token | rotate tokens |
| POST | `/api/auth/logout` | refresh token | revoke one session |
| POST | `/api/auth/logout-all` | Bearer | revoke every session |
| GET | `/api/auth/me` | Bearer | current user |
| GET | `/api/projects` | Bearer | own projects (all for admins) |
| POST | `/api/projects` | Bearer | upload a room photo |
| GET | `/api/projects/{id}` | Bearer | project + render history |
| POST | `/api/projects/{id}/mask` | Bearer | upload the wall mask |
| POST | `/api/projects/{id}/renders` | Bearer | render color or texture |
| GET | `/api/renders/{id}` | Bearer | poll a render |
| DELETE | `/api/projects/{id}` | Bearer | delete project and files |
| GET | `/api/media/{path}` | Bearer | private photo/mask/render file |
| GET | `/api/admin/users` | admin | list/search users |
| GET | `/api/admin/users/{id}` | admin | read a user |
| PATCH | `/api/admin/users/{id}` | admin | change role or active state |
| GET | `/api/admin/stats` | admin | counts |
| GET | `/api/textures` | public | texture manifest |

## Test

```bash
pytest
```

The suite covers auth, token rotation/reuse, roles, ownership, protected media,
path-traversal rejection, upload/pixel limits, security headers, render error
redaction, file permissions, token cleanup, rate limits, and the project/render
flow.

Optional security checks:

```bash
pip install pip-audit bandit
pip-audit -r requirements-dev.txt
bandit -q -r app
```

## Command-line helpers

```bash
# 1a. rough mask by flood-filling from one or more points on the wall
python -m scripts.quick_mask samples/room.jpg --seed 0.5 0.4 --tolerance 60

# 1b. or semantic wall segmentation with SegFormer-B0 (downloads ~15 MB once)
python -m scripts.auto_mask samples/room.jpg --seed 0.35 0.38

# 2. render a new wall color or a texture
python -m scripts.render_demo samples/room.jpg samples/room_mask.png \
    --color "#7C8F6B"
python -m scripts.render_demo samples/room.jpg samples/room_mask.png \
    --texture assets/textures/lime-plaster.jpg --scale 1.5
```

`auto_mask.py` keeps the model's "wall" class and then filters by chroma
distance from a seed point, which removes ceilings and floors the model
mislabels. `onnxruntime` is only needed for this dev helper (it is in
`requirements-dev.txt`).

## Textures

Drop seamless tiles in `assets/textures/` and list them in
`assets/textures/manifest.json`:

```json
{
  "version": 1,
  "textures": [
    {
      "id": "plaster",
      "name": "Lime plaster",
      "category": "plaster",
      "file": "plaster.jpg",
      "thumb": "plaster_thumb.jpg",
      "avg_color": "#D8CFC0",
      "default_scale": 1.0
    }
  ]
}
```

`GET /api/textures` returns them and `/textures/...` serves the files.

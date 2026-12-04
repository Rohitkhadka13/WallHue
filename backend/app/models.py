from datetime import datetime, timezone

from sqlmodel import Field, SQLModel


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class User(SQLModel, table=True):
    __tablename__ = "users"

    id: str = Field(primary_key=True)
    email: str = Field(index=True, unique=True)
    password_hash: str
    role: str = Field(default="user", index=True)
    is_active: bool = True
    created_at: datetime = Field(default_factory=utcnow)
    updated_at: datetime = Field(default_factory=utcnow)
    last_login_at: datetime | None = None


class RefreshToken(SQLModel, table=True):
    __tablename__ = "refresh_tokens"

    id: str = Field(primary_key=True)
    user_id: str = Field(foreign_key="users.id", index=True)
    # Only a SHA-256 digest is stored. The raw token is returned to the client.
    token_hash: str = Field(index=True, unique=True)
    family_id: str = Field(index=True)
    created_at: datetime = Field(default_factory=utcnow)
    expires_at: datetime
    revoked_at: datetime | None = None
    replaced_by_id: str | None = None
    user_agent: str | None = None
    ip_address: str | None = None


class Project(SQLModel, table=True):
    id: str = Field(primary_key=True)
    owner_id: str | None = Field(default=None, foreign_key="users.id", index=True)
    photo_path: str
    mask_path: str | None = None
    thumb_path: str
    width: int
    height: int
    created_at: datetime = Field(default_factory=utcnow)


class Render(SQLModel, table=True):
    id: str = Field(primary_key=True)
    project_id: str = Field(foreign_key="project.id", index=True)
    kind: str
    params_json: str
    status: str = "queued"
    result_path: str | None = None
    error: str | None = None
    created_at: datetime = Field(default_factory=utcnow)
    completed_at: datetime | None = None

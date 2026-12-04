from datetime import datetime
from typing import Literal

from pydantic import BaseModel, EmailStr, Field, model_validator

from .config import PASSWORD_MAX_LENGTH, PASSWORD_MIN_LENGTH


class SignupRequest(BaseModel):
    email: EmailStr
    password: str = Field(
        min_length=PASSWORD_MIN_LENGTH,
        max_length=PASSWORD_MAX_LENGTH,
    )


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(
        min_length=PASSWORD_MIN_LENGTH,
        max_length=PASSWORD_MAX_LENGTH,
    )


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=20, max_length=512)


class LogoutRequest(RefreshRequest):
    pass


class UserRead(BaseModel):
    id: str
    email: str
    role: Literal["user", "admin"]
    is_active: bool
    created_at: datetime
    last_login_at: datetime | None = None


class AuthResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    refresh_expires_in: int
    user: UserRead


class UserList(BaseModel):
    items: list[UserRead]
    total: int
    limit: int
    offset: int


class UserUpdate(BaseModel):
    role: Literal["user", "admin"] | None = None
    is_active: bool | None = None

    @model_validator(mode="after")
    def _check_at_least_one_field(self) -> "UserUpdate":
        if self.role is None and self.is_active is None:
            raise ValueError("Provide role and/or is_active")
        return self


class AdminStats(BaseModel):
    users: int
    active_users: int
    admins: int
    projects: int
    renders: int


class ProjectRead(BaseModel):
    id: str
    owner_id: str | None = None
    width: int
    height: int
    created_at: datetime
    photo_url: str
    thumb_url: str
    mask_url: str | None = None


class RenderCreate(BaseModel):
    kind: Literal["color", "texture"]
    color: str | None = Field(default=None, max_length=64)
    strength: float = Field(default=1.0, ge=0.0, le=1.0)
    texture_id: str | None = Field(default=None, max_length=64)
    texture_scale: float | None = Field(default=None, ge=0.25, le=4.0)
    texture_strength: float = Field(default=0.55, ge=0.0, le=1.0)
    tint: str | None = Field(default=None, max_length=64)
    tint_strength: float = Field(default=1.0, ge=0.0, le=1.0)

    @model_validator(mode="after")
    def _check_required(self) -> "RenderCreate":
        if self.kind == "color" and not self.color:
            raise ValueError("color is required when kind='color'")
        if self.kind == "texture" and not self.texture_id:
            raise ValueError("texture_id is required when kind='texture'")
        return self


class RenderRead(BaseModel):
    id: str
    project_id: str
    kind: str
    params: dict
    status: str
    result_url: str | None = None
    error: str | None = None
    created_at: datetime
    completed_at: datetime | None = None


class ProjectDetail(ProjectRead):
    renders: list[RenderRead] = Field(default_factory=list)


class TextureRead(BaseModel):
    id: str
    name: str
    category: str
    tile_url: str
    thumb_url: str
    avg_color: str
    default_scale: float

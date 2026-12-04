import json

from .models import Project, Render, User
from .schemas import ProjectRead, RenderRead, UserRead
from .services.storage import media_url


def project_to_read(project: Project) -> ProjectRead:
    return ProjectRead(
        id=project.id,
        owner_id=project.owner_id,
        width=project.width,
        height=project.height,
        created_at=project.created_at,
        photo_url=media_url(project.photo_path) or "",
        thumb_url=media_url(project.thumb_path) or "",
        mask_url=media_url(project.mask_path),
    )


def render_to_read(render: Render) -> RenderRead:
    # Older rows may contain raw exception text; never return it to a client.
    error = "Render failed" if render.status == "failed" and render.error else None
    return RenderRead(
        id=render.id,
        project_id=render.project_id,
        kind=render.kind,
        params=json.loads(render.params_json),
        status=render.status,
        result_url=media_url(render.result_path),
        error=error,
        created_at=render.created_at,
        completed_at=render.completed_at,
    )


def user_to_read(user: User) -> UserRead:
    return UserRead(
        id=user.id,
        email=user.email,
        role=user.role,
        is_active=user.is_active,
        created_at=user.created_at,
        last_login_at=user.last_login_at,
    )

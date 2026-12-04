import logging
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, status
from PIL import ImageColor
from sqlmodel import Session

from ..config import RENDER_RATE_LIMIT, RENDER_RATE_LIMIT_WINDOW
from ..db import get_session
from ..deps import get_accessible_project_or_404, get_current_user
from ..models import Render, User, utcnow
from ..presenters import render_to_read
from ..schemas import RenderCreate, RenderRead
from ..services import renderer, storage
from ..services.rate_limit import enforce_user_limit
from ..services.textures import get_texture

router = APIRouter(prefix="/api", tags=["renders"])
logger = logging.getLogger(__name__)


def _validated_color(value: str, field: str) -> str:
    try:
        ImageColor.getrgb(value)
    except ValueError as exc:
        raise HTTPException(
            status_code=422, detail=f"Invalid {field}: {value!r}"
        ) from exc
    return value


@router.post(
    "/projects/{project_id}/renders",
    response_model=RenderRead,
    status_code=status.HTTP_201_CREATED,
)
def create_render(
    project_id: str,
    payload: RenderCreate,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> RenderRead:
    project = get_accessible_project_or_404(project_id, session, user)
    if not project.mask_path:
        raise HTTPException(
            status_code=409, detail="Upload a wall mask before rendering"
        )

    color = payload.color
    texture = None
    if payload.kind == "color":
        if color is None:
            raise HTTPException(status_code=422, detail="color is required")
        _validated_color(color, "color")
    else:
        if payload.texture_id is None:
            raise HTTPException(status_code=422, detail="texture_id is required")
        texture = get_texture(payload.texture_id)
        if texture is None:
            raise HTTPException(status_code=404, detail="Texture not found")
        if not texture.tile_path.exists():
            raise HTTPException(status_code=500, detail="Texture file is missing")
        if payload.tint:
            _validated_color(payload.tint, "tint")

    enforce_user_limit(
        user.id,
        scope="render",
        limit=RENDER_RATE_LIMIT,
        window_seconds=RENDER_RATE_LIMIT_WINDOW,
    )

    render = Render(
        id=uuid4().hex,
        project_id=project_id,
        kind=payload.kind,
        params_json=payload.model_dump_json(),
        status="processing",
    )
    session.add(render)
    session.commit()

    photo_path = storage.abs_path(project.photo_path)
    mask_path = storage.abs_path(project.mask_path)

    if payload.kind == "texture" and texture is None:
        raise HTTPException(status_code=500, detail="Texture is missing")

    try:
        if payload.kind == "color":
            image = renderer.render_color(
                photo_path, mask_path, color, strength=payload.strength
            )
        else:
            image = renderer.render_texture(
                photo_path,
                mask_path,
                texture.tile_path,
                scale=payload.texture_scale or texture.default_scale,
                strength=payload.texture_strength,
                tint=payload.tint,
                tint_strength=payload.tint_strength,
            )
        result_rel = storage.save_render(project_id, render.id, image)
    except Exception as exc:  # noqa: BLE001 - record the failure for the client
        # Keep filesystem paths and internal exception text out of the response.
        logger.exception("Render %s failed for project %s", render.id, project_id)
        render.status = "failed"
        render.error = "Render failed"
        render.completed_at = utcnow()
        session.add(render)
        session.commit()
        raise HTTPException(
            status_code=500, detail="Render failed. Please try again."
        ) from exc

    render.status = "done"
    render.result_path = result_rel
    render.completed_at = utcnow()
    session.add(render)
    session.commit()
    session.refresh(render)
    return render_to_read(render)


@router.get("/renders/{render_id}", response_model=RenderRead)
def get_render(
    render_id: str,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> RenderRead:
    render = session.get(Render, render_id)
    if render is None:
        raise HTTPException(status_code=404, detail="Render not found")
    get_accessible_project_or_404(render.project_id, session, user)
    return render_to_read(render)

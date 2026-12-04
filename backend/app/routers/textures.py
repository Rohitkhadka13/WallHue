from fastapi import APIRouter

from ..schemas import TextureRead
from ..services.textures import load_textures

router = APIRouter(prefix="/api/textures", tags=["textures"])


@router.get("", response_model=list[TextureRead])
def list_textures() -> list[TextureRead]:
    return [
        TextureRead(
            id=texture.id,
            name=texture.name,
            category=texture.category,
            tile_url=f"/textures/{texture.tile_rel}",
            thumb_url=f"/textures/{texture.thumb_rel}",
            avg_color=texture.avg_color,
            default_scale=texture.default_scale,
        )
        for texture in load_textures()
    ]

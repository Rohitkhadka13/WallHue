from __future__ import annotations

import json
from dataclasses import dataclass

from ..config import TEXTURES_DIR


@dataclass(frozen=True)
class TextureInfo:
    id: str
    name: str
    category: str
    tile_rel: str
    thumb_rel: str
    avg_color: str
    default_scale: float

    @property
    def tile_path(self):
        return TEXTURES_DIR / self.tile_rel


def load_textures() -> list[TextureInfo]:
    manifest = TEXTURES_DIR / "manifest.json"
    if not manifest.exists():
        return []

    data = json.loads(manifest.read_text(encoding="utf-8"))
    textures: list[TextureInfo] = []
    for item in data.get("textures", []):
        textures.append(
            TextureInfo(
                id=item["id"],
                name=item.get("name", item["id"]),
                category=item.get("category", "other"),
                tile_rel=item["file"],
                thumb_rel=item.get("thumb", item["file"]),
                avg_color=item.get("avg_color", "#CCCCCC"),
                default_scale=float(item.get("default_scale", 1.0)),
            )
        )
    return textures


def get_texture(texture_id: str) -> TextureInfo | None:
    for texture in load_textures():
        if texture.id == texture_id:
            return texture
    return None

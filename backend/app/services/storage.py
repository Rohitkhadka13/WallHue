import shutil
import warnings
from io import BytesIO
from pathlib import Path

from fastapi import UploadFile
from PIL import Image, ImageOps

from ..config import (
    MAX_EDGE,
    MAX_INPUT_PIXELS,
    MEDIA_DIR,
    RENDER_JPEG_QUALITY,
    THUMB_EDGE,
)


class UploadTooLarge(ValueError):
    """The request body exceeded the configured upload limit."""


def _chmod(path: Path, mode: int) -> None:
    try:
        path.chmod(mode)
    except OSError:
        # Best effort: some filesystems (or Windows) do not support POSIX modes.
        pass


def ensure_private_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True, mode=0o700)
    _chmod(path, 0o700)


def secure_media_tree() -> None:
    """Tighten modes on media written by older versions of the app."""
    ensure_private_dir(MEDIA_DIR)
    projects = MEDIA_DIR / "projects"
    ensure_private_dir(projects)
    for path in projects.rglob("*"):
        _chmod(path, 0o700 if path.is_dir() else 0o600)


def project_dir(project_id: str) -> Path:
    return MEDIA_DIR / "projects" / project_id


def abs_path(rel_path: str) -> Path:
    return MEDIA_DIR / rel_path


def media_url(rel_path: str | None) -> str | None:
    # Project media is private and served through the authenticated media route.
    return f"/api/media/{rel_path}" if rel_path else None


async def read_upload(upload: UploadFile, max_bytes: int) -> bytes:
    """Read at most max_bytes + 1 so an oversized upload is never buffered."""
    try:
        data = await upload.read(max_bytes + 1)
    finally:
        await upload.close()
    if len(data) > max_bytes:
        raise UploadTooLarge
    return data


def _load_image(data: bytes, error_message: str) -> Image.Image:
    """Open and decode an untrusted image after a header-level pixel check."""
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", Image.DecompressionBombWarning)
            img = Image.open(BytesIO(data))
    except Image.DecompressionBombError as exc:
        raise ValueError("Image dimensions are too large") from exc
    except (OSError, ValueError) as exc:
        raise ValueError(error_message) from exc

    width, height = img.size
    if width <= 0 or height <= 0 or width * height > MAX_INPUT_PIXELS:
        img.close()
        megapixels = MAX_INPUT_PIXELS / 1_000_000
        raise ValueError(f"Image is too large (max {megapixels:g} megapixels)")

    try:
        img.load()
    except Image.DecompressionBombError as exc:
        img.close()
        raise ValueError("Image dimensions are too large") from exc
    except (OSError, ValueError) as exc:
        img.close()
        raise ValueError(error_message) from exc
    return img


def normalize_photo(data: bytes) -> Image.Image:
    img = _load_image(data, "Unsupported or corrupt image file")
    try:
        img = ImageOps.exif_transpose(img)
        img = img.convert("RGB")
    except (OSError, ValueError) as exc:
        raise ValueError("Unsupported or corrupt image file") from exc

    if max(img.size) > MAX_EDGE:
        img.thumbnail((MAX_EDGE, MAX_EDGE), Image.Resampling.LANCZOS)
    return img


def save_project_photo(project_id: str, img: Image.Image) -> tuple[str, str]:
    ensure_private_dir(project_dir(project_id))

    photo_rel = f"projects/{project_id}/photo.jpg"
    thumb_rel = f"projects/{project_id}/thumb.jpg"

    photo_path = abs_path(photo_rel)
    thumb_path = abs_path(thumb_rel)
    img.save(photo_path, "JPEG", quality=RENDER_JPEG_QUALITY, optimize=True)
    _chmod(photo_path, 0o600)

    thumb = img.copy()
    thumb.thumbnail((THUMB_EDGE, THUMB_EDGE), Image.Resampling.LANCZOS)
    thumb.save(thumb_path, "JPEG", quality=85, optimize=True)
    _chmod(thumb_path, 0o600)

    return photo_rel, thumb_rel


def save_mask(project_id: str, data: bytes, width: int, height: int) -> str:
    ensure_private_dir(project_dir(project_id))
    img = _load_image(data, "Mask must be a PNG or JPEG image")
    img = img.convert("L")
    if img.getextrema() == (0, 0):
        raise ValueError("Mask is empty — paint at least part of the wall")

    if img.size != (width, height):
        img = img.resize((width, height), Image.Resampling.NEAREST)

    rel = f"projects/{project_id}/mask.png"
    path = abs_path(rel)
    img.save(path, "PNG")
    _chmod(path, 0o600)
    return rel


def save_render(project_id: str, render_id: str, img: Image.Image) -> str:
    rel = f"projects/{project_id}/renders/{render_id}.jpg"
    path = abs_path(rel)
    ensure_private_dir(path.parent)
    img.save(path, "JPEG", quality=RENDER_JPEG_QUALITY, optimize=True)
    _chmod(path, 0o600)
    return rel


def delete_project_files(project_id: str) -> None:
    shutil.rmtree(project_dir(project_id), ignore_errors=True)

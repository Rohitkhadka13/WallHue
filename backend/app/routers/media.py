from pathlib import Path, PurePosixPath

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from sqlmodel import Session

from ..config import MEDIA_DIR
from ..db import get_session
from ..deps import get_accessible_project_or_404, get_current_user
from ..models import User

router = APIRouter(prefix="/api/media", tags=["media"])


def _not_found() -> HTTPException:
    return HTTPException(status_code=404, detail="File not found")


def _safe_media_path(project_id: str, file_path: str) -> Path:
    """Resolve a media path only if it stays inside this project's directory."""
    if "\\" in file_path:
        raise _not_found()

    parts = PurePosixPath(file_path).parts
    if (
        len(parts) < 3
        or parts[0] != "projects"
        or parts[1] != project_id
        or any(part in {".", ".."} for part in parts)
    ):
        raise _not_found()

    try:
        project_root = (MEDIA_DIR / "projects" / project_id).resolve()
        path = (MEDIA_DIR / file_path).resolve()
        if not path.is_relative_to(project_root) or not path.is_file():
            raise _not_found()
    except (OSError, ValueError) as exc:
        raise _not_found() from exc
    return path


@router.get("/{file_path:path}")
def get_media(
    file_path: str,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> FileResponse:
    parts = PurePosixPath(file_path).parts
    if len(parts) < 3 or parts[0] != "projects":
        raise _not_found()

    project_id = parts[1]
    get_accessible_project_or_404(project_id, session, user)
    path = _safe_media_path(project_id, file_path)

    return FileResponse(
        path,
        headers={"Cache-Control": "private, max-age=300"},
    )

from uuid import uuid4

from fastapi import (
    APIRouter,
    Depends,
    File,
    HTTPException,
    Response,
    UploadFile,
    status,
)
from sqlmodel import Session, select

from ..config import (
    MASK_UPLOAD_RATE_LIMIT,
    MASK_UPLOAD_RATE_LIMIT_WINDOW,
    MAX_UPLOAD_BYTES,
    PROJECT_CREATE_RATE_LIMIT,
    PROJECT_CREATE_RATE_LIMIT_WINDOW,
)
from ..db import get_session
from ..deps import get_accessible_project_or_404, get_current_user
from ..models import Project, Render, User
from ..presenters import project_to_read, render_to_read
from ..schemas import ProjectDetail, ProjectRead
from ..services import storage
from ..services.rate_limit import enforce_user_limit

router = APIRouter(prefix="/api/projects", tags=["projects"])


@router.post("", response_model=ProjectRead, status_code=status.HTTP_201_CREATED)
async def create_project(
    photo: UploadFile = File(...),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> ProjectRead:
    enforce_user_limit(
        user.id,
        scope="project-create",
        limit=PROJECT_CREATE_RATE_LIMIT,
        window_seconds=PROJECT_CREATE_RATE_LIMIT_WINDOW,
    )

    try:
        data = await storage.read_upload(photo, MAX_UPLOAD_BYTES)
    except storage.UploadTooLarge as exc:
        max_mb = MAX_UPLOAD_BYTES / (1024 * 1024)
        raise HTTPException(
            status_code=413, detail=f"Photo is too large (max {max_mb:g} MB)"
        ) from exc

    try:
        img = storage.normalize_photo(data)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc

    project_id = uuid4().hex
    photo_rel, thumb_rel = storage.save_project_photo(project_id, img)
    project = Project(
        id=project_id,
        owner_id=user.id,
        photo_path=photo_rel,
        thumb_path=thumb_rel,
        width=img.width,
        height=img.height,
    )
    session.add(project)
    session.commit()
    session.refresh(project)
    return project_to_read(project)


@router.get("", response_model=list[ProjectRead])
def list_projects(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> list[ProjectRead]:
    statement = select(Project)
    if user.role != "admin":
        statement = statement.where(Project.owner_id == user.id)
    projects = session.exec(statement.order_by(Project.created_at.desc())).all()
    return [project_to_read(project) for project in projects]


@router.get("/{project_id}", response_model=ProjectDetail)
def get_project(
    project_id: str,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> ProjectDetail:
    project = get_accessible_project_or_404(project_id, session, user)
    renders = session.exec(
        select(Render)
        .where(Render.project_id == project_id)
        .order_by(Render.created_at.desc())
    ).all()
    base = project_to_read(project)
    return ProjectDetail(
        **base.model_dump(),
        renders=[render_to_read(render) for render in renders],
    )


@router.post("/{project_id}/mask", response_model=ProjectRead)
async def upload_mask(
    project_id: str,
    mask: UploadFile = File(...),
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> ProjectRead:
    project = get_accessible_project_or_404(project_id, session, user)
    enforce_user_limit(
        user.id,
        scope="mask-upload",
        limit=MASK_UPLOAD_RATE_LIMIT,
        window_seconds=MASK_UPLOAD_RATE_LIMIT_WINDOW,
    )

    try:
        data = await storage.read_upload(mask, MAX_UPLOAD_BYTES)
    except storage.UploadTooLarge as exc:
        max_mb = MAX_UPLOAD_BYTES / (1024 * 1024)
        raise HTTPException(
            status_code=413, detail=f"Mask is too large (max {max_mb:g} MB)"
        ) from exc

    try:
        mask_rel = storage.save_mask(project_id, data, project.width, project.height)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc

    project.mask_path = mask_rel
    session.add(project)
    session.commit()
    session.refresh(project)
    return project_to_read(project)


@router.delete("/{project_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_project(
    project_id: str,
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Response:
    project = get_accessible_project_or_404(project_id, session, user)
    renders = session.exec(select(Render).where(Render.project_id == project_id)).all()
    for render in renders:
        session.delete(render)
    # Flush the render deletes before deleting their project (no ORM relationship).
    session.flush()
    session.delete(project)
    session.commit()
    storage.delete_project_files(project_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)

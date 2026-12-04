from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlmodel import Session

from .db import get_session
from .models import Project, User
from .services.security import InvalidAccessToken, decode_access_token

bearer_scheme = HTTPBearer(
    auto_error=False,
    scheme_name="AccessToken",
    description="JWT access token returned by /api/auth/login or /api/auth/refresh.",
)


def _unauthorized(detail: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail=detail,
        headers={"WWW-Authenticate": "Bearer"},
    )


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    session: Session = Depends(get_session),
) -> User:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _unauthorized("Not authenticated")

    try:
        payload = decode_access_token(credentials.credentials)
    except InvalidAccessToken as exc:
        raise _unauthorized(str(exc)) from exc

    user = session.get(User, payload["sub"])
    if user is None or not user.is_active:
        raise _unauthorized("Invalid or expired access token")
    return user


def require_admin(user: User = Depends(get_current_user)) -> User:
    if user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin access required",
        )
    return user


def get_project_or_404(project_id: str, session: Session) -> Project:
    project = session.get(Project, project_id)
    if project is None:
        raise HTTPException(status_code=404, detail="Project not found")
    return project


def user_can_access_project(user: User, project: Project) -> bool:
    if user.role == "admin":
        return True
    return project.owner_id is not None and project.owner_id == user.id


def get_accessible_project_or_404(
    project_id: str,
    session: Session,
    user: User,
) -> Project:
    project = get_project_or_404(project_id, session)
    # Return 404 rather than 403 so project IDs cannot be probed.
    if not user_can_access_project(user, project):
        raise HTTPException(status_code=404, detail="Project not found")
    return project

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func
from sqlmodel import Session, select

from ..db import get_session
from ..deps import require_admin
from ..models import Project, Render, User, utcnow
from ..presenters import user_to_read
from ..schemas import AdminStats, UserList, UserRead, UserUpdate
from ..services.security import revoke_all_user_tokens

router = APIRouter(prefix="/api/admin", tags=["admin"])


def _count(session: Session, model, *conditions) -> int:
    statement = select(func.count()).select_from(model)
    if conditions:
        statement = statement.where(*conditions)
    return session.exec(statement).one()


@router.get("/users", response_model=UserList)
def list_users(
    q: str | None = Query(default=None, max_length=200),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _admin: User = Depends(require_admin),
    session: Session = Depends(get_session),
) -> UserList:
    condition = None
    if q and q.strip():
        condition = func.lower(User.email).contains(q.strip().lower())

    total_statement = select(func.count()).select_from(User)
    users_statement = select(User)
    if condition is not None:
        total_statement = total_statement.where(condition)
        users_statement = users_statement.where(condition)

    total = session.exec(total_statement).one()
    users = session.exec(
        users_statement.order_by(User.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return UserList(
        items=[user_to_read(user) for user in users],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.get("/users/{user_id}", response_model=UserRead)
def get_user(
    user_id: str,
    _admin: User = Depends(require_admin),
    session: Session = Depends(get_session),
) -> UserRead:
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    return user_to_read(user)


@router.patch("/users/{user_id}", response_model=UserRead)
def update_user(
    user_id: str,
    payload: UserUpdate,
    admin: User = Depends(require_admin),
    session: Session = Depends(get_session),
) -> UserRead:
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")

    role_changed = payload.role is not None and payload.role != user.role
    deactivating = payload.is_active is False and user.is_active
    promoting = payload.is_active is True and not user.is_active

    if user.id == admin.id and (role_changed or deactivating):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="You cannot change your own role or deactivate your own account",
        )

    losing_admin = (
        user.role == "admin"
        and user.is_active
        and (payload.role == "user" or payload.is_active is False)
    )
    if losing_admin:
        other_admins = _count(
            session,
            User,
            User.role == "admin",
            User.is_active.is_(True),
            User.id != user.id,
        )
        if other_admins == 0:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="At least one active admin is required",
            )

    if payload.role is not None:
        user.role = payload.role
    if payload.is_active is not None:
        user.is_active = payload.is_active
    user.updated_at = utcnow()
    session.add(user)
    session.commit()

    if role_changed or deactivating or promoting:
        # Existing refresh sessions must not keep an old role/active state alive.
        revoke_all_user_tokens(session, user.id)

    session.refresh(user)
    return user_to_read(user)


@router.get("/stats", response_model=AdminStats)
def stats(
    _admin: User = Depends(require_admin),
    session: Session = Depends(get_session),
) -> AdminStats:
    return AdminStats(
        users=_count(session, User),
        active_users=_count(session, User, User.is_active.is_(True)),
        admins=_count(session, User, User.role == "admin"),
        projects=_count(session, Project),
        renders=_count(session, Render),
    )

import logging
import time
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlmodel import Session, select

from ..config import (
    LOGIN_EMAIL_RATE_LIMIT,
    LOGIN_EMAIL_RATE_LIMIT_WINDOW,
    LOGIN_RATE_LIMIT,
    LOGIN_RATE_LIMIT_WINDOW,
    REFRESH_RATE_LIMIT,
    REFRESH_RATE_LIMIT_WINDOW,
    SIGNUP_RATE_LIMIT,
    SIGNUP_RATE_LIMIT_WINDOW,
)
from ..db import get_session
from ..deps import get_current_user
from ..models import User, utcnow
from ..presenters import user_to_read
from ..schemas import (
    AuthResponse,
    LoginRequest,
    LogoutRequest,
    RefreshRequest,
    SignupRequest,
    UserRead,
)
from ..services.rate_limit import (
    enforce_identity_limit,
    enforce_ip_limit,
    enforce_user_limit,
)
from ..services.security import (
    InvalidRefreshToken,
    RefreshTokenReuse,
    access_token_expires_in,
    create_access_token,
    hash_password,
    issue_refresh_token,
    normalize_email,
    refresh_token_expires_in,
    revoke_all_user_tokens,
    revoke_refresh_token,
    rotate_refresh_token,
    verify_dummy_password,
    verify_password,
)

router = APIRouter(prefix="/api/auth", tags=["auth"])
logger = logging.getLogger(__name__)

_REFRESH_LOCK_RETRIES = 3


def _request_meta(request: Request) -> tuple[str | None, str | None]:
    user_agent = request.headers.get("user-agent")
    ip_address = request.client.host if request.client else None
    return user_agent, ip_address


def _auth_response(user: User, refresh_token: str) -> AuthResponse:
    return AuthResponse(
        access_token=create_access_token(user),
        refresh_token=refresh_token,
        expires_in=access_token_expires_in(),
        refresh_expires_in=refresh_token_expires_in(),
        user=user_to_read(user),
    )


def _no_store(response: Response) -> None:
    response.headers["Cache-Control"] = "no-store"


def _invalid_credentials() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid email or password",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _guard_login(request: Request, email: str) -> None:
    enforce_ip_limit(
        request,
        scope="login",
        limit=LOGIN_RATE_LIMIT,
        window_seconds=LOGIN_RATE_LIMIT_WINDOW,
    )
    enforce_identity_limit(
        f"email:{normalize_email(email)}",
        scope="login-email",
        limit=LOGIN_EMAIL_RATE_LIMIT,
        window_seconds=LOGIN_EMAIL_RATE_LIMIT_WINDOW,
    )


@router.post(
    "/signup",
    response_model=AuthResponse,
    status_code=status.HTTP_201_CREATED,
)
def signup(
    payload: SignupRequest,
    request: Request,
    response: Response,
    session: Session = Depends(get_session),
) -> AuthResponse:
    enforce_ip_limit(
        request,
        scope="signup",
        limit=SIGNUP_RATE_LIMIT,
        window_seconds=SIGNUP_RATE_LIMIT_WINDOW,
    )

    email = normalize_email(str(payload.email))
    existing = session.exec(select(User).where(User.email == email)).first()
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists",
        )

    user = User(
        id=uuid4().hex,
        email=email,
        password_hash=hash_password(payload.password),
        role="user",
    )
    session.add(user)
    user_agent, ip_address = _request_meta(request)
    try:
        # Flush the user first so the refresh token's foreign key resolves.
        session.flush()
        raw_refresh, _ = issue_refresh_token(
            session,
            user.id,
            user_agent=user_agent,
            ip_address=ip_address,
        )
        session.commit()
    except IntegrityError as exc:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists",
        ) from exc

    session.refresh(user)
    _no_store(response)
    return _auth_response(user, raw_refresh)


@router.post("/login", response_model=AuthResponse)
def login(
    payload: LoginRequest,
    request: Request,
    response: Response,
    session: Session = Depends(get_session),
) -> AuthResponse:
    _guard_login(request, str(payload.email))
    email = normalize_email(str(payload.email))
    user = session.exec(select(User).where(User.email == email)).first()

    if user is None:
        verify_dummy_password(payload.password)
        raise _invalid_credentials()

    valid, upgraded_hash = verify_password(payload.password, user.password_hash)
    if not valid:
        raise _invalid_credentials()
    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account has been disabled",
        )

    if upgraded_hash:
        user.password_hash = upgraded_hash
    user.last_login_at = utcnow()
    user.updated_at = utcnow()
    user_agent, ip_address = _request_meta(request)
    raw_refresh, _ = issue_refresh_token(
        session,
        user.id,
        user_agent=user_agent,
        ip_address=ip_address,
    )
    session.add(user)
    session.commit()
    session.refresh(user)

    _no_store(response)
    return _auth_response(user, raw_refresh)


def _rotate_with_lock_retry(
    session: Session,
    raw_token: str,
    *,
    user_agent: str | None,
    ip_address: str | None,
) -> tuple[User, str]:
    """Retry a rolled-back rotation when SQLite reports a busy database."""
    for attempt in range(_REFRESH_LOCK_RETRIES):
        try:
            return rotate_refresh_token(
                session,
                raw_token,
                user_agent=user_agent,
                ip_address=ip_address,
            )
        except OperationalError as exc:
            session.rollback()
            message = str(exc).lower()
            if "locked" not in message and "busy" not in message:
                raise
            if attempt + 1 >= _REFRESH_LOCK_RETRIES:
                logger.warning(
                    "Refresh rotation failed after %s attempts",
                    _REFRESH_LOCK_RETRIES,
                    exc_info=exc,
                )
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail="Authentication is temporarily busy. Please retry.",
                    headers={"Retry-After": "1"},
                ) from exc
            time.sleep(0.05 * (attempt + 1))


@router.post("/refresh", response_model=AuthResponse)
def refresh(
    payload: RefreshRequest,
    request: Request,
    response: Response,
    session: Session = Depends(get_session),
) -> AuthResponse:
    enforce_ip_limit(
        request,
        scope="refresh",
        limit=REFRESH_RATE_LIMIT,
        window_seconds=REFRESH_RATE_LIMIT_WINDOW,
    )

    user_agent, ip_address = _request_meta(request)
    try:
        user, raw_refresh = _rotate_with_lock_retry(
            session,
            payload.refresh_token,
            user_agent=user_agent,
            ip_address=ip_address,
        )
    except RefreshTokenReuse as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(exc),
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc
    except InvalidRefreshToken as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired refresh token",
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc

    _no_store(response)
    return _auth_response(user, raw_refresh)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(
    payload: LogoutRequest,
    request: Request,
    session: Session = Depends(get_session),
) -> Response:
    enforce_ip_limit(
        request,
        scope="logout",
        limit=REFRESH_RATE_LIMIT,
        window_seconds=REFRESH_RATE_LIMIT_WINDOW,
    )
    revoke_refresh_token(session, payload.refresh_token)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/logout-all", status_code=status.HTTP_204_NO_CONTENT)
def logout_all(
    user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
) -> Response:
    enforce_user_limit(
        user.id,
        scope="logout-all",
        limit=10,
        window_seconds=60,
    )
    revoke_all_user_tokens(session, user.id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=UserRead)
def me(user: User = Depends(get_current_user)) -> UserRead:
    return user_to_read(user)

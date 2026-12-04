"""Password hashing, JWTs, and rotating refresh-token sessions."""

from __future__ import annotations

import hashlib
import secrets
from datetime import datetime, timedelta, timezone
from functools import lru_cache
from uuid import uuid4

import jwt
from pwdlib import PasswordHash
from sqlalchemy import and_, delete, or_, update
from sqlmodel import Session, select

from ..config import (
    ACCESS_TOKEN_TTL_MINUTES,
    JWT_ALGORITHM,
    JWT_AUDIENCE,
    JWT_ISSUER,
    REFRESH_TOKEN_RETENTION_DAYS,
    REFRESH_TOKEN_TTL_DAYS,
    SECRET_KEY,
)
from ..models import RefreshToken, User, utcnow

_password_hash = PasswordHash.recommended()


class InvalidAccessToken(Exception):
    pass


class InvalidRefreshToken(Exception):
    pass


class RefreshTokenReuse(InvalidRefreshToken):
    pass


@lru_cache(maxsize=1)
def _dummy_hash() -> str:
    return _password_hash.hash(secrets.token_urlsafe(16))


def normalize_email(email: str) -> str:
    return email.strip().lower()


def hash_password(password: str) -> str:
    return _password_hash.hash(password)


def verify_password(password: str, hashed: str) -> tuple[bool, str | None]:
    """Return (valid, upgraded_hash). Corrupt hashes fail closed."""
    try:
        return _password_hash.verify_and_update(password, hashed)
    except Exception:
        return False, None


def verify_dummy_password(password: str) -> None:
    """Spend the same Argon2 work when an email does not exist."""
    try:
        _password_hash.verify(password, _dummy_hash())
    except Exception:  # noqa: BLE001 - timing work must never block login
        return


def create_access_token(user: User) -> str:
    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(minutes=ACCESS_TOKEN_TTL_MINUTES)
    payload = {
        "sub": user.id,
        "role": user.role,
        "type": "access",
        "jti": secrets.token_hex(16),
        "iat": int(now.timestamp()),
        "exp": int(expires_at.timestamp()),
        "iss": JWT_ISSUER,
        "aud": JWT_AUDIENCE,
    }
    return jwt.encode(payload, SECRET_KEY, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str) -> dict:
    try:
        payload = jwt.decode(
            token,
            SECRET_KEY,
            algorithms=[JWT_ALGORITHM],
            audience=JWT_AUDIENCE,
            issuer=JWT_ISSUER,
            options={"require": ["exp", "iat", "sub", "type"]},
        )
    except jwt.InvalidTokenError as exc:
        raise InvalidAccessToken("Invalid or expired access token") from exc

    if payload.get("type") != "access" or not isinstance(payload.get("sub"), str):
        raise InvalidAccessToken("Invalid access token")
    return payload


def access_token_expires_in() -> int:
    return ACCESS_TOKEN_TTL_MINUTES * 60


def refresh_token_expires_in() -> int:
    return REFRESH_TOKEN_TTL_DAYS * 24 * 60 * 60


def hash_refresh_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def _new_refresh_token(
    user_id: str,
    *,
    family_id: str | None = None,
    user_agent: str | None = None,
    ip_address: str | None = None,
) -> tuple[str, RefreshToken]:
    raw_token = f"rt_{secrets.token_urlsafe(48)}"
    token = RefreshToken(
        id=uuid4().hex,
        user_id=user_id,
        token_hash=hash_refresh_token(raw_token),
        family_id=family_id or uuid4().hex,
        expires_at=utcnow() + timedelta(days=REFRESH_TOKEN_TTL_DAYS),
        user_agent=(user_agent or "")[:255] or None,
        ip_address=ip_address,
    )
    return raw_token, token


def issue_refresh_token(
    session: Session,
    user_id: str,
    *,
    family_id: str | None = None,
    user_agent: str | None = None,
    ip_address: str | None = None,
) -> tuple[str, RefreshToken]:
    """Create a refresh token in the current transaction (caller commits)."""
    raw_token, token = _new_refresh_token(
        user_id,
        family_id=family_id,
        user_agent=user_agent,
        ip_address=ip_address,
    )
    session.add(token)
    return raw_token, token


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value


def _revoke_all_active(session: Session, user_id: str, now: datetime) -> None:
    session.execute(
        update(RefreshToken)
        .where(
            RefreshToken.user_id == user_id,
            RefreshToken.revoked_at.is_(None),
        )
        .values(revoked_at=now)
    )


def rotate_refresh_token(
    session: Session,
    raw_token: str,
    *,
    user_agent: str | None = None,
    ip_address: str | None = None,
) -> tuple[User, str]:
    """Validate and rotate a refresh token.

    A previously rotated token being presented again is treated as theft:
    every active session for that user is revoked.
    """
    now = utcnow()
    stored = session.exec(
        select(RefreshToken).where(
            RefreshToken.token_hash == hash_refresh_token(raw_token)
        )
    ).first()

    if stored is None:
        raise InvalidRefreshToken("Invalid or expired refresh token")

    user = session.get(User, stored.user_id)

    if stored.revoked_at is not None:
        if stored.replaced_by_id is not None and user is not None:
            _revoke_all_active(session, user.id, now)
            session.commit()
            raise RefreshTokenReuse(
                "Refresh token reuse detected; all sessions have been revoked"
            )
        raise InvalidRefreshToken("Invalid or expired refresh token")

    if _as_utc(stored.expires_at) <= now:
        stored.revoked_at = now
        session.add(stored)
        session.commit()
        raise InvalidRefreshToken("Invalid or expired refresh token")

    if user is None or not user.is_active:
        stored.revoked_at = now
        session.add(stored)
        session.commit()
        raise InvalidRefreshToken("Invalid or expired refresh token")

    raw_new, new_token = _new_refresh_token(
        user.id,
        family_id=stored.family_id,
        user_agent=user_agent,
        ip_address=ip_address,
    )
    session.add(new_token)

    # Claim the old row atomically so two concurrent refreshes cannot both win.
    result = session.execute(
        update(RefreshToken)
        .where(
            RefreshToken.id == stored.id,
            RefreshToken.revoked_at.is_(None),
        )
        .values(revoked_at=now, replaced_by_id=new_token.id)
    )
    if result.rowcount != 1:
        session.rollback()
        _revoke_all_active(session, user.id, now)
        session.commit()
        raise RefreshTokenReuse(
            "Refresh token reuse detected; all sessions have been revoked"
        )

    session.commit()
    session.refresh(user)
    return user, raw_new


def revoke_refresh_token(session: Session, raw_token: str) -> None:
    """Idempotently revoke one refresh token (logout)."""
    stored = session.exec(
        select(RefreshToken).where(
            RefreshToken.token_hash == hash_refresh_token(raw_token)
        )
    ).first()
    if stored is None or stored.revoked_at is not None:
        return
    stored.revoked_at = utcnow()
    session.add(stored)
    session.commit()


def revoke_all_user_tokens(session: Session, user_id: str) -> None:
    _revoke_all_active(session, user_id, utcnow())
    session.commit()


def cleanup_refresh_tokens(
    session: Session,
    *,
    retention_days: int | None = None,
) -> int:
    """Delete expired/revoked token rows past the retention window.

    Reuse detection only needs recent history; keeping every session forever
    grows the SQLite database without adding security.
    """
    days = REFRESH_TOKEN_RETENTION_DAYS if retention_days is None else retention_days
    cutoff = utcnow() - timedelta(days=max(0, days))
    result = session.execute(
        delete(RefreshToken).where(
            or_(
                RefreshToken.expires_at < cutoff,
                and_(
                    RefreshToken.revoked_at.is_not(None),
                    RefreshToken.revoked_at < cutoff,
                ),
            )
        )
    )
    session.commit()
    return int(result.rowcount or 0)

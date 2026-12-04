"""Small in-process sliding-window rate limiter.

This is intentionally per-process and zero-dependency. If the API is ever
scaled to multiple workers, replace the store with Redis or a shared database.
"""

from __future__ import annotations

import math
import threading
import time
from collections import deque
from dataclasses import dataclass

from fastapi import HTTPException, Request, status

from ..config import (
    GLOBAL_RATE_LIMIT,
    GLOBAL_RATE_LIMIT_WINDOW,
)


@dataclass(frozen=True)
class RateLimitResult:
    allowed: bool
    limit: int
    remaining: int
    retry_after: int
    reset_after: int

    def headers(self) -> dict[str, str]:
        return {
            "X-RateLimit-Limit": str(self.limit),
            "X-RateLimit-Remaining": str(self.remaining),
            "X-RateLimit-Reset": str(self.reset_after),
            **({"Retry-After": str(self.retry_after)} if not self.allowed else {}),
        }


class SlidingWindowRateLimiter:
    def __init__(self) -> None:
        self._events: dict[str, deque[float]] = {}
        self._lock = threading.Lock()
        self._last_cleanup = time.monotonic()

    def consume(self, key: str, limit: int, window_seconds: int) -> RateLimitResult:
        if limit <= 0 or window_seconds <= 0:
            return RateLimitResult(True, max(limit, 0), 0, 0, 0)

        now = time.monotonic()
        cutoff = now - window_seconds

        with self._lock:
            bucket = self._events.get(key)
            if bucket is None:
                bucket = deque()
                self._events[key] = bucket

            while bucket and bucket[0] <= cutoff:
                bucket.popleft()

            if len(bucket) >= limit:
                retry_after = max(1, math.ceil(bucket[0] + window_seconds - now))
                return RateLimitResult(
                    allowed=False,
                    limit=limit,
                    remaining=0,
                    retry_after=retry_after,
                    reset_after=retry_after,
                )

            bucket.append(now)
            reset_after = max(1, math.ceil(bucket[0] + window_seconds - now))
            self._maybe_cleanup(now)
            return RateLimitResult(
                allowed=True,
                limit=limit,
                remaining=limit - len(bucket),
                retry_after=0,
                reset_after=reset_after,
            )

    def _maybe_cleanup(self, now: float) -> None:
        if now - self._last_cleanup < 300:
            return
        cutoff = now - 7200
        stale = [
            key
            for key, bucket in self._events.items()
            if not bucket or bucket[-1] < cutoff
        ]
        for key in stale:
            self._events.pop(key, None)
        self._last_cleanup = now

    def reset(self) -> None:
        with self._lock:
            self._events.clear()
            self._last_cleanup = time.monotonic()


limiter = SlidingWindowRateLimiter()


def client_ip(request: Request) -> str:
    # Do not trust X-Forwarded-For unless a trusted proxy layer is configured.
    return request.client.host if request.client else "unknown"


def _raise_rate_limited(result: RateLimitResult) -> None:
    raise HTTPException(
        status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        detail="Too many requests. Please try again later.",
        headers=result.headers(),
    )


def enforce_ip_limit(
    request: Request,
    scope: str,
    limit: int,
    window_seconds: int,
) -> RateLimitResult:
    result = limiter.consume(
        f"ip:{client_ip(request)}:{scope}",
        limit=limit,
        window_seconds=window_seconds,
    )
    if not result.allowed:
        _raise_rate_limited(result)
    return result


def enforce_identity_limit(
    identity: str,
    scope: str,
    limit: int,
    window_seconds: int,
) -> RateLimitResult:
    result = limiter.consume(
        f"{scope}:{identity}",
        limit=limit,
        window_seconds=window_seconds,
    )
    if not result.allowed:
        _raise_rate_limited(result)
    return result


def enforce_user_limit(
    user_id: str,
    scope: str,
    limit: int,
    window_seconds: int,
) -> RateLimitResult:
    return enforce_identity_limit(
        f"user:{user_id}",
        scope=scope,
        limit=limit,
        window_seconds=window_seconds,
    )


def global_limit_for_ip(request: Request) -> RateLimitResult:
    return limiter.consume(
        f"ip:{client_ip(request)}:global",
        limit=GLOBAL_RATE_LIMIT,
        window_seconds=GLOBAL_RATE_LIMIT_WINDOW,
    )

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlmodel import Session

from .config import CORS_ORIGINS, DATA_DIR, MAX_REQUEST_BYTES, TEXTURES_DIR
from .db import engine, init_db
from .middleware import (
    BodySizeLimitMiddleware,
    GlobalRateLimitMiddleware,
    SecurityHeadersMiddleware,
)
from .routers import admin, auth, media, projects, renders, textures
from .services import storage
from .services.security import cleanup_refresh_tokens

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_: FastAPI):
    storage.ensure_private_dir(DATA_DIR)
    storage.secure_media_tree()
    TEXTURES_DIR.mkdir(parents=True, exist_ok=True)
    init_db()

    with Session(engine) as session:
        removed = cleanup_refresh_tokens(session)
    if removed:
        logger.info("Removed %s stale refresh tokens", removed)
    yield


app = FastAPI(
    title="AI Home Decor API",
    version="0.2.0",
    description=(
        "Wall-only room recoloring API with JWT access tokens, rotating "
        "refresh tokens, role-based access, and per-IP/per-user rate limits."
    ),
    lifespan=lifespan,
)


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(
    _request: Request, exc: RequestValidationError
) -> JSONResponse:
    # FastAPI echoes the invalid value by default, which can expose passwords.
    errors = [
        {key: value for key, value in error.items() if key != "input"}
        for error in exc.errors()
    ]
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content={"detail": jsonable_encoder(errors)},
    )


# Middleware is applied in reverse order: security headers wrap CORS, which
# wraps the body-size guard and the rate limiter. This keeps 413/429 responses
# browser-readable.
app.add_middleware(GlobalRateLimitMiddleware)
app.add_middleware(BodySizeLimitMiddleware, max_bytes=MAX_REQUEST_BYTES)
app.add_middleware(
    CORSMiddleware,
    allow_origins=CORS_ORIGINS,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(SecurityHeadersMiddleware)

app.include_router(auth.router)
app.include_router(admin.router)
app.include_router(projects.router)
app.include_router(renders.router)
app.include_router(media.router)
app.include_router(textures.router)

app.mount(
    "/textures", StaticFiles(directory=TEXTURES_DIR, check_dir=False), name="textures"
)


@app.get("/")
def root() -> dict:
    return {"name": "AI Home Decor API", "docs": "/docs"}


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}

import os
import secrets
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent


def _path_from_env(name: str, default: Path) -> Path:
    value = os.getenv(name)
    return Path(value).expanduser().resolve() if value else default


def _int_from_env(name: str, default: int) -> int:
    value = os.getenv(name)
    if value is None:
        return default
    try:
        return int(value)
    except ValueError as exc:
        raise RuntimeError(f"{name} must be an integer") from exc


def _load_secret_key() -> str:
    """Use AIHD_SECRET_KEY, or persist a generated key under data/."""
    configured = os.getenv("AIHD_SECRET_KEY")
    if configured:
        if len(configured) < 32:
            raise RuntimeError("AIHD_SECRET_KEY must be at least 32 characters")
        return configured

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    try:
        DATA_DIR.chmod(0o700)
    except OSError:
        pass
    secret_path = DATA_DIR / "secret.key"
    try:
        key = secret_path.read_text(encoding="utf-8").strip()
    except FileNotFoundError:
        key = secrets.token_urlsafe(64)
        secret_path.write_text(f"{key}\n", encoding="utf-8")

    # Tighten permissions even if the file was created by an older version.
    try:
        secret_path.chmod(0o600)
    except OSError:
        pass

    if len(key) < 32:
        raise RuntimeError(f"Secret key in {secret_path} is too short")
    return key


MEDIA_DIR = _path_from_env("AIHD_MEDIA_DIR", BASE_DIR / "media")
DATA_DIR = _path_from_env("AIHD_DATA_DIR", BASE_DIR / "data")
TEXTURES_DIR = _path_from_env("AIHD_TEXTURES_DIR", BASE_DIR / "assets" / "textures")

DATABASE_URL = f"sqlite:///{DATA_DIR / 'app.db'}"

MAX_UPLOAD_BYTES = _int_from_env("AIHD_MAX_UPLOAD_BYTES", 12 * 1024 * 1024)
# Reject the HTTP body before multipart parsing spools an unbounded file to disk.
MAX_REQUEST_BYTES = _int_from_env(
    "AIHD_MAX_REQUEST_BYTES", MAX_UPLOAD_BYTES + 1024 * 1024
)
# Decode-time pixel cap, checked from the image header before img.load().
MAX_INPUT_PIXELS = _int_from_env("AIHD_MAX_INPUT_PIXELS", 40_000_000)
MAX_EDGE = 2048
THUMB_EDGE = 512
RENDER_JPEG_QUALITY = 92
MASK_FEATHER_RATIO = 0.004

# --- auth ------------------------------------------------------------------
SECRET_KEY = _load_secret_key()
JWT_ALGORITHM = "HS256"
JWT_ISSUER = "aihd-api"
JWT_AUDIENCE = "aihd-app"
ACCESS_TOKEN_TTL_MINUTES = _int_from_env("AIHD_ACCESS_TOKEN_TTL_MINUTES", 15)
REFRESH_TOKEN_TTL_DAYS = _int_from_env("AIHD_REFRESH_TOKEN_TTL_DAYS", 30)
# Revoked/expired rows are kept briefly so reuse detection still has history.
REFRESH_TOKEN_RETENTION_DAYS = _int_from_env("AIHD_REFRESH_TOKEN_RETENTION_DAYS", 7)
PASSWORD_MIN_LENGTH = 8
PASSWORD_MAX_LENGTH = 128

# --- rate limits -----------------------------------------------------------
# All windows are in seconds.
GLOBAL_RATE_LIMIT = _int_from_env("AIHD_GLOBAL_RATE_LIMIT", 240)
GLOBAL_RATE_LIMIT_WINDOW = _int_from_env("AIHD_GLOBAL_RATE_LIMIT_WINDOW", 60)

SIGNUP_RATE_LIMIT = _int_from_env("AIHD_SIGNUP_RATE_LIMIT", 10)
SIGNUP_RATE_LIMIT_WINDOW = _int_from_env("AIHD_SIGNUP_RATE_LIMIT_WINDOW", 3600)

LOGIN_RATE_LIMIT = _int_from_env("AIHD_LOGIN_RATE_LIMIT", 10)
LOGIN_RATE_LIMIT_WINDOW = _int_from_env("AIHD_LOGIN_RATE_LIMIT_WINDOW", 60)
LOGIN_EMAIL_RATE_LIMIT = _int_from_env("AIHD_LOGIN_EMAIL_RATE_LIMIT", 5)
LOGIN_EMAIL_RATE_LIMIT_WINDOW = _int_from_env("AIHD_LOGIN_EMAIL_RATE_LIMIT_WINDOW", 60)

REFRESH_RATE_LIMIT = _int_from_env("AIHD_REFRESH_RATE_LIMIT", 30)
REFRESH_RATE_LIMIT_WINDOW = _int_from_env("AIHD_REFRESH_RATE_LIMIT_WINDOW", 60)

PROJECT_CREATE_RATE_LIMIT = _int_from_env("AIHD_PROJECT_CREATE_RATE_LIMIT", 30)
PROJECT_CREATE_RATE_LIMIT_WINDOW = _int_from_env(
    "AIHD_PROJECT_CREATE_RATE_LIMIT_WINDOW", 3600
)

MASK_UPLOAD_RATE_LIMIT = _int_from_env("AIHD_MASK_UPLOAD_RATE_LIMIT", 60)
MASK_UPLOAD_RATE_LIMIT_WINDOW = _int_from_env(
    "AIHD_MASK_UPLOAD_RATE_LIMIT_WINDOW", 3600
)

RENDER_RATE_LIMIT = _int_from_env("AIHD_RENDER_RATE_LIMIT", 60)
RENDER_RATE_LIMIT_WINDOW = _int_from_env("AIHD_RENDER_RATE_LIMIT_WINDOW", 3600)

CORS_ORIGINS = [
    origin.strip()
    for origin in os.getenv("AIHD_CORS_ORIGINS", "*").split(",")
    if origin.strip()
] or ["*"]

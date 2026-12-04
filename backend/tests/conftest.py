import os
import tempfile
from pathlib import Path

_TMP = Path(tempfile.mkdtemp(prefix="aihd-test-"))
os.environ["AIHD_MEDIA_DIR"] = str(_TMP / "media")
os.environ["AIHD_DATA_DIR"] = str(_TMP / "data")
os.environ["AIHD_TEXTURES_DIR"] = str(_TMP / "textures")
os.environ["AIHD_SECRET_KEY"] = "test-secret-key-" + "x" * 48

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlmodel import SQLModel  # noqa: E402

from app.config import DATA_DIR  # noqa: E402
from app.db import engine  # noqa: E402
from app.main import app  # noqa: E402
from app.services.rate_limit import limiter  # noqa: E402


@pytest.fixture()
def client():
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    limiter.reset()
    SQLModel.metadata.drop_all(engine)
    SQLModel.metadata.create_all(engine)
    with TestClient(app) as test_client:
        yield test_client
    limiter.reset()

from collections.abc import Iterator

from sqlalchemy import event, inspect, text
from sqlmodel import Session, SQLModel, create_engine

from .config import DATA_DIR, DATABASE_URL

engine = create_engine(
    DATABASE_URL,
    connect_args={"check_same_thread": False},
)


@event.listens_for(engine, "connect")
def _enable_sqlite_foreign_keys(dbapi_connection, _connection_record) -> None:
    cursor = dbapi_connection.cursor()
    cursor.execute("PRAGMA foreign_keys=ON")
    cursor.execute("PRAGMA busy_timeout=5000")
    cursor.execute("PRAGMA journal_mode=WAL")
    cursor.close()


def _migrate_sqlite() -> None:
    """Apply the small schema changes that create_all cannot make."""
    if engine.dialect.name != "sqlite":
        return

    inspector = inspect(engine)
    if "project" not in inspector.get_table_names():
        return

    columns = {column["name"] for column in inspector.get_columns("project")}
    with engine.begin() as connection:
        if "owner_id" not in columns:
            connection.execute(
                text(
                    "ALTER TABLE project "
                    "ADD COLUMN owner_id VARCHAR REFERENCES users(id)"
                )
            )
        connection.execute(
            text("CREATE INDEX IF NOT EXISTS ix_project_owner_id ON project (owner_id)")
        )


def _secure_data_files() -> None:
    try:
        DATA_DIR.chmod(0o700)
    except OSError:
        pass
    for path in DATA_DIR.iterdir():
        if not path.is_file():
            continue
        try:
            path.chmod(0o600)
        except OSError:
            pass


def init_db() -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    SQLModel.metadata.create_all(engine)
    _migrate_sqlite()
    _secure_data_files()


def get_session() -> Iterator[Session]:
    with Session(engine) as session:
        yield session

from collections.abc import Generator
from pathlib import Path

from sqlalchemy import Engine
from sqlmodel import Session, SQLModel, create_engine

from app.config import Settings
from app.models import User


def build_engine(database_url: str) -> Engine:
    connect_args = {"check_same_thread": False} if database_url.startswith("sqlite") else {}
    if database_url.startswith("sqlite:///"):
        db_path = database_url.removeprefix("sqlite:///")
        if db_path and db_path != ":memory:":
            Path(db_path).parent.mkdir(parents=True, exist_ok=True)
    return create_engine(database_url, connect_args=connect_args)


def _migrate_relics_table(engine: Engine) -> None:
    if engine.dialect.name != "sqlite":
        return
    with engine.begin() as conn:
        rows = conn.exec_driver_sql("PRAGMA table_info(relics)").fetchall()
        existing_cols = {row[1] for row in rows}
        for col, ddl in (
            ("is_spicy", "ALTER TABLE relics ADD COLUMN is_spicy INTEGER NOT NULL DEFAULT 0"),
            ("u1_blur_thumb", "ALTER TABLE relics ADD COLUMN u1_blur_thumb VARCHAR"),
            ("u2_blur_thumb", "ALTER TABLE relics ADD COLUMN u2_blur_thumb VARCHAR"),
            ("u1_audio", "ALTER TABLE relics ADD COLUMN u1_audio VARCHAR"),
            ("u1_audio_duration_ms", "ALTER TABLE relics ADD COLUMN u1_audio_duration_ms INTEGER"),
            ("u2_audio", "ALTER TABLE relics ADD COLUMN u2_audio VARCHAR"),
            ("u2_audio_duration_ms", "ALTER TABLE relics ADD COLUMN u2_audio_duration_ms INTEGER"),
        ):
            if col not in existing_cols:
                conn.exec_driver_sql(ddl)


def init_db(engine: Engine, settings: Settings) -> None:
    SQLModel.metadata.create_all(engine)
    _migrate_relics_table(engine)
    with Session(engine) as session:
        for uid, name, token in (
            ("u1", settings.u1_name, settings.u1_token),
            ("u2", settings.u2_name, settings.u2_token),
        ):
            user = session.get(User, uid)
            if user is None:
                session.add(User(id=uid, name=name, token=token))
            else:
                user.name = name
                user.token = token
        session.commit()


def session_generator(engine: Engine) -> Generator[Session, None, None]:
    with Session(engine) as session:
        yield session

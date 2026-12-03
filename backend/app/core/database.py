import os
from functools import lru_cache
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import SQLAlchemyError

ROOT = Path(__file__).resolve().parents[3]


def database_url() -> str:
    load_dotenv(ROOT / ".env", override=False)
    url = os.environ.get("ORDIX_DATABASE_URL")
    if not url:
        raise RuntimeError("ORDIX_DATABASE_URL is not configured")
    return url


@lru_cache(maxsize=1)
def get_engine() -> Engine:
    return create_engine(database_url(), pool_pre_ping=True,
                         connect_args={"connect_timeout": 3})


def database_ready() -> bool:
    try:
        with get_engine().connect() as connection:
            return bool(connection.execute(
                text("SELECT version_num FROM alembic_version")
            ).scalar())
    except (RuntimeError, SQLAlchemyError):
        return False

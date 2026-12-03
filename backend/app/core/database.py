import os
from functools import lru_cache
from pathlib import Path

from alembic.config import Config
from alembic.runtime.migration import MigrationContext
from alembic.script import ScriptDirectory
from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.engine import Engine
from sqlalchemy.exc import SQLAlchemyError

ROOT = Path(__file__).resolve().parents[3]
BACKEND = ROOT / "backend"


def database_url() -> str:
    load_dotenv(ROOT / ".env", override=False)
    url = os.environ.get("ORDIX_DATABASE_URL")
    if not url:
        raise RuntimeError("ORDIX_DATABASE_URL is not configured")
    return url


@lru_cache(maxsize=1)
def get_engine() -> Engine:
    return create_engine(
        database_url(), pool_pre_ping=True,
        connect_args={"connect_timeout": 3},
    )


@lru_cache(maxsize=1)
def expected_migration_heads() -> frozenset[str]:
    config = Config()
    config.set_main_option("script_location", str(BACKEND / "migrations"))
    return frozenset(ScriptDirectory.from_config(config).get_heads())


def migration_heads_match(current: tuple[str, ...], expected: frozenset[str]) -> bool:
    return bool(expected) and frozenset(current) == expected


def database_ready() -> bool:
    try:
        with get_engine().connect() as connection:
            current = MigrationContext.configure(connection).get_current_heads()
            return migration_heads_match(current, expected_migration_heads())
    except (RuntimeError, SQLAlchemyError):
        return False

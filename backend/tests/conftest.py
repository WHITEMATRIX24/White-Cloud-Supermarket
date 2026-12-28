import os
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager, asynccontextmanager
from pathlib import Path
from uuid import uuid4

import pytest
from alembic.config import Config
from sqlalchemy import text
from sqlalchemy.engine import Connection, make_url
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession, create_async_engine
from sqlalchemy.schema import CreateSchema, DropSchema

from alembic import command


def pytest_sessionstart() -> None:
    database = os.getenv("TEST_DATABASE_URL")
    redis = os.getenv("TEST_REDIS_URL")
    if not (database or redis or os.getenv("APP_ENV") == "test"):
        return
    expected_db = (
        "postgresql+asyncpg://integration_test:integration_test_only@db-test:5432/white_cloud_test"
    )
    expected_redis = "redis://redis-test:6379/0"
    if (
        os.getenv("APP_ENV") != "test"
        or not database
        or make_url(database) != make_url(expected_db)
        or database != os.getenv("DATABASE_URL")
        or redis != expected_redis
        or redis != os.getenv("REDIS_URL")
        or os.getenv("CELERY_BROKER_URL") != "redis://redis-test:6379/1"
        or os.getenv("CELERY_RESULT_BACKEND") != "redis://redis-test:6379/2"
    ):
        raise pytest.UsageError("Run integration tests with docker-compose.test.yml.")


def migration_config(connection: Connection) -> Config:
    backend = Path(__file__).resolve().parents[1]
    config = Config(backend / "alembic.ini")
    config.set_main_option("script_location", str(backend / "alembic"))
    config.attributes["connection"] = connection
    return config


@pytest.fixture
async def database_connection() -> AsyncIterator[AsyncConnection]:
    database_url = os.getenv("TEST_DATABASE_URL")
    if not database_url:
        pytest.skip("Set TEST_DATABASE_URL to run PostgreSQL integration tests")

    engine = create_async_engine(database_url)
    try:
        async with engine.connect() as connection:
            transaction = await connection.begin()
            try:
                schema = f"test_white_cloud_{uuid4().hex}"
                await connection.execute(CreateSchema(schema))
                await connection.execute(text(f'SET LOCAL search_path TO "{schema}"'))
                await connection.run_sync(
                    lambda conn: command.upgrade(migration_config(conn), "head")
                )
                yield connection
            finally:
                await transaction.rollback()
    finally:
        await engine.dispose()


@pytest.fixture
async def concurrent_sessions() -> AsyncIterator[
    Callable[[], AbstractAsyncContextManager[AsyncSession]]
]:
    database_url = os.getenv("TEST_DATABASE_URL")
    if not database_url:
        pytest.skip("Set TEST_DATABASE_URL to run PostgreSQL integration tests")

    schema = f"test_white_cloud_parallel_{uuid4().hex}"
    engine = create_async_engine(
        database_url, connect_args={"server_settings": {"search_path": schema}}
    )
    try:
        async with engine.begin() as connection:
            await connection.execute(CreateSchema(schema))
            await connection.execute(text(f'SET LOCAL search_path TO "{schema}"'))
            await connection.run_sync(lambda conn: command.upgrade(migration_config(conn), "head"))

        @asynccontextmanager
        async def scoped_session() -> AsyncIterator[AsyncSession]:
            async with AsyncSession(bind=engine, expire_on_commit=False) as session:
                yield session
                await session.commit()

        try:
            yield scoped_session
        finally:
            async with engine.begin() as connection:
                await connection.execute(DropSchema(schema, cascade=True))
    finally:
        await engine.dispose()

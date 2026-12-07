"""Opt-in isolated loopback fixture used by the Staff Flutter wire test."""

import asyncio
import os
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
import uvicorn
from fastapi import FastAPI
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession, AsyncTransaction
from test_staff_auth import seed_staff

from app.core.config import settings
from app.db.session import get_db_session
from app.main import app
from app.modules.identity.authorization import RoleCode
from app.modules.identity.staff_models import AuthSession


async def test_serve_staff_fixture(
    database_connection: AsyncConnection, monkeypatch: pytest.MonkeyPatch
):
    assert os.getenv("WHITE_CLOUD_STAFF_E2E") == "true"
    assert settings.app_env == "test"
    staff = await seed_staff(database_connection, "receiving.wire", RoleCode.RECEIVER)

    async def override_session() -> AsyncIterator[AsyncSession]:
        async with AsyncSession(
            bind=database_connection, join_transaction_mode="create_savepoint"
        ) as session:
            yield session

    monkeypatch.setitem(app.dependency_overrides, get_db_session, override_session)
    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    done = asyncio.Event()

    @fixture.post("/__staff_test__/expire")
    async def expire():
        transaction: AsyncTransaction
        async with database_connection.begin_nested() as transaction:
            assert transaction.is_active
            await database_connection.execute(
                AuthSession.__table__.update()
                .where(AuthSession.user_id == staff.user_id)
                .values(access_expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )
        return {"ok": True}

    @fixture.post("/__staff_test__/completed")
    async def completed():
        done.set()
        return {"ok": True}

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        await asyncio.wait_for(done.wait(), timeout=180)
    finally:
        server.should_exit = True
        await task

import os
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from httpx import ASGITransport, AsyncClient
from pydantic import SecretStr
from pyotp import parse_uri
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.core.config import settings
from app.db.session import get_db_session
from app.main import app
from app.modules.audit.models import AuditEvent
from app.modules.identity import router as staff_router
from app.modules.identity.authorization import RoleCode
from app.modules.identity.login_limits import login_attempt_allowed
from app.modules.identity.models import User
from app.modules.identity.provision_staff import StaffEnrollment, provision_staff
from app.modules.identity.staff_models import AuthSession, RefreshToken, StaffCredential
from app.modules.platform.models import LegalEntity, Store

STAFF_AUTH = f"{settings.api_v1_prefix}/staff/auth"
PASSWORD = "fixture-password-for-white-cloud"


@pytest.fixture
async def client(
    database_connection: AsyncConnection, monkeypatch: pytest.MonkeyPatch
) -> AsyncIterator[AsyncClient]:
    async def override_session() -> AsyncIterator[AsyncSession]:
        async with AsyncSession(
            bind=database_connection, join_transaction_mode="create_savepoint"
        ) as session:
            yield session

    async def allow_login_attempt(*_: object) -> bool:
        return True

    monkeypatch.setattr(staff_router, "login_attempt_allowed", allow_login_attempt)
    app.dependency_overrides[get_db_session] = override_session
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            yield client
    finally:
        app.dependency_overrides.pop(get_db_session)


async def seed_staff(
    connection: AsyncConnection, login_name: str, role: RoleCode
) -> StaffEnrollment:
    async with AsyncSession(bind=connection, join_transaction_mode="create_savepoint") as session:
        async with session.begin():
            store_id = None
            if role != RoleCode.SUPER_ADMIN:
                legal_entity = LegalEntity(code="WC", legal_name="White Cloud")
                session.add(legal_entity)
                await session.flush()
                store = Store(legal_entity_id=legal_entity.id, code="PILOT", name="Pilot store")
                session.add(store)
                await session.flush()
                store_id = store.id
            return await provision_staff(
                session,
                login_name=login_name,
                employee_code="STAFF-1",
                display_name="Test Employee",
                role=role,
                store_id=store_id,
                password=PASSWORD,
            )


def bearer(access_token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {access_token}"}


async def test_staff_login_rotation_replay_and_logout(
    client: AsyncClient, database_connection: AsyncConnection
) -> None:
    enrollment = await seed_staff(database_connection, "receiving.test", RoleCode.RECEIVER)
    payload = {"login_name": "RECEIVING.TEST", "password": PASSWORD}
    login = await client.post(f"{STAFF_AUTH}/login", json=payload)
    assert login.status_code == 200
    assert login.headers["Cache-Control"] == "no-store"
    tokens = login.json()
    access = bearer(tokens["access_token"])
    profile = await client.get(f"{STAFF_AUTH}/me", headers=access)
    assert profile.status_code == 200
    assert profile.json()["user_id"] == str(enrollment.user_id)
    assert profile.json()["roles"][0]["role_code"] == RoleCode.RECEIVER
    assert profile.json()["mfa_verified"] is False

    assert (await database_connection.scalar(select(StaffCredential.password_hash))) != PASSWORD
    assert (await database_connection.scalar(select(AuthSession.access_token_hash))) != tokens[
        "access_token"
    ]
    assert (await database_connection.scalar(select(RefreshToken.token_hash))) != tokens[
        "refresh_token"
    ]

    refresh = {"refresh_token": tokens["refresh_token"]}
    rotated = await client.post(f"{STAFF_AUTH}/refresh", json=refresh)
    assert rotated.status_code == 200
    replacement = rotated.json()
    assert replacement["refresh_token"] != tokens["refresh_token"]
    assert (await client.get(f"{STAFF_AUTH}/me", headers=access)).status_code == 401
    assert (await client.post(f"{STAFF_AUTH}/refresh", json=refresh)).status_code == 401
    assert (
        await client.get(f"{STAFF_AUTH}/me", headers=bearer(replacement["access_token"]))
    ).status_code == 401
    assert (
        await client.post(
            f"{STAFF_AUTH}/refresh", json={"refresh_token": replacement["refresh_token"]}
        )
    ).status_code == 401

    signed_in_again = (await client.post(f"{STAFF_AUTH}/login", json=payload)).json()
    access = bearer(signed_in_again["access_token"])
    assert (await client.post(f"{STAFF_AUTH}/logout", headers=access)).status_code == 204
    assert (await client.post(f"{STAFF_AUTH}/logout", headers=access)).status_code == 204
    assert (await client.get(f"{STAFF_AUTH}/me", headers=access)).status_code == 401
    expiring = (await client.post(f"{STAFF_AUTH}/login", json=payload)).json()
    elapsed = datetime.now(UTC) - timedelta(seconds=1)
    await database_connection.execute(
        AuthSession.__table__.update()
        .where(AuthSession.user_id == enrollment.user_id, AuthSession.revoked_at.is_(None))
        .values(access_expires_at=elapsed, expires_at=elapsed)
    )
    assert (
        await client.get(f"{STAFF_AUTH}/me", headers=bearer(expiring["access_token"]))
    ).status_code == 401
    assert (
        await client.post(
            f"{STAFF_AUTH}/refresh", json={"refresh_token": expiring["refresh_token"]}
        )
    ).status_code == 401
    actions = (await database_connection.scalars(select(AuditEvent.action))).all()
    assert actions.count("staff.refresh_replay") == 1
    assert actions.count("staff.logout") == 1


async def test_privileged_login_requires_mfa_and_rejects_reused_code(
    client: AsyncClient, database_connection: AsyncConnection, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    enrollment = await seed_staff(database_connection, "admin.test", RoleCode.SUPER_ADMIN)
    assert enrollment.authenticator_uri is not None
    payload = {"login_name": "admin.test", "password": PASSWORD}
    no_mfa = await client.post(f"{STAFF_AUTH}/login", json=payload)
    bad_password = await client.post(
        f"{STAFF_AUTH}/login", json=payload | {"password": "incorrect"}
    )
    assert no_mfa.status_code == bad_password.status_code == 401
    assert no_mfa.json()["detail"]["code"] == "MFA_REQUIRED"
    assert bad_password.json() == {"detail": "Invalid staff credentials or session"}

    otp = parse_uri(enrollment.authenticator_uri).now()
    first = await client.post(f"{STAFF_AUTH}/login", json=payload | {"totp_code": otp})
    assert first.status_code == 200
    repeated = await client.post(f"{STAFF_AUTH}/login", json=payload | {"totp_code": otp})
    assert repeated.status_code == 401
    access = bearer(first.json()["access_token"])
    identity = await client.get(f"{STAFF_AUTH}/me", headers=access)
    assert identity.status_code == 200
    assert identity.json()["mfa_verified"] is True

    await database_connection.execute(User.__table__.update().values(status="SUSPENDED"))
    assert (await client.get(f"{STAFF_AUTH}/me", headers=access)).status_code == 401


async def test_validation_errors_redact_tokens() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.post(
            f"{STAFF_AUTH}/refresh", json={"refresh_token": "example-secret"}
        )
    assert response.status_code == 422
    assert "example-secret" not in response.text


async def test_login_limits_per_account_and_source() -> None:
    redis_url = os.getenv("TEST_REDIS_URL")
    if not redis_url:
        pytest.skip("Set TEST_REDIS_URL to run Redis login throttling tests")
    async with Redis.from_url(redis_url) as client:
        source, account = uuid4().hex, uuid4().hex
        for _ in range(10):
            assert await login_attempt_allowed(client, source, account)
        assert not await login_attempt_allowed(client, uuid4().hex, account)
        for _ in range(50):
            assert await login_attempt_allowed(client, source, uuid4().hex)
        assert not await login_attempt_allowed(client, source, uuid4().hex)

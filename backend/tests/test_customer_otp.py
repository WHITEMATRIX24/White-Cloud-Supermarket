from asyncio import gather
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import SecretStr
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.core.config import settings
from app.db.session import get_db_session
from app.main import app
from app.modules.identity import customer_router
from app.modules.identity.customer_models import CustomerOtpChallenge, CustomerProfile
from app.modules.identity.customer_otp import (
    OtpDeliveryError,
    create_challenge,
    get_otp_sender,
    mark_sent,
    verify_challenge,
)
from app.modules.identity.models import UserRole
from app.modules.identity.sessions import SessionTokens, resolve_actor, rotate_tokens

CUSTOMER_AUTH = f"{settings.api_v1_prefix}/customer/auth"
STAFF_AUTH = f"{settings.api_v1_prefix}/staff/auth"
PHONE = "+919876543210"


class TestSender:
    __test__ = False

    def __init__(self) -> None:
        self.codes: dict[str, str] = {}
        self.fail = False

    async def send_code(self, *, phone_e164: str, code: str, message_id: UUID) -> None:
        if self.fail:
            raise OtpDeliveryError
        self.codes[str(message_id)] = code


@pytest.fixture
async def otp_client(
    database_connection: AsyncConnection, monkeypatch: pytest.MonkeyPatch
) -> AsyncIterator[tuple[AsyncClient, TestSender]]:
    sender = TestSender()
    monkeypatch.setattr(settings, "customer_otp_secret", SecretStr(uuid4().hex + uuid4().hex))

    async def override_db() -> AsyncIterator[AsyncSession]:
        async with AsyncSession(
            bind=database_connection, join_transaction_mode="create_savepoint"
        ) as db:
            yield db

    async def allow(*_: object) -> bool:
        return True

    monkeypatch.setattr(customer_router, "allow_attempts", allow)
    app.dependency_overrides[get_db_session] = override_db
    app.dependency_overrides[get_otp_sender] = lambda: sender
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            yield client, sender
    finally:
        app.dependency_overrides.pop(get_db_session)
        app.dependency_overrides.pop(get_otp_sender)


async def start_otp(client: AsyncClient, sender: TestSender) -> tuple[str, str]:
    response = await client.post(f"{CUSTOMER_AUTH}/otp", json={"phone_e164": PHONE})
    assert response.status_code == 202
    assert set(response.json()) == {"challenge_id", "expires_at"}
    challenge_id = response.json()["challenge_id"]
    return challenge_id, sender.codes[challenge_id]


async def test_customer_otp_creates_one_account_and_isolates_staff_sessions(
    otp_client: tuple[AsyncClient, TestSender], database_connection: AsyncConnection
) -> None:
    client, sender = otp_client
    challenge, code = await start_otp(client, sender)
    confirm_body = {"challenge_id": challenge, "code": code}
    confirm = await client.post(f"{CUSTOMER_AUTH}/otp/confirm", json=confirm_body)
    assert confirm.status_code == 200
    tokens = confirm.json()
    assert (await client.post(f"{CUSTOMER_AUTH}/otp/confirm", json=confirm_body)).status_code == 401
    access = {"Authorization": f"Bearer {tokens['access_token']}"}
    customer = await client.get(f"{CUSTOMER_AUTH}/me", headers=access)
    assert customer.status_code == 200
    assert (await client.get(f"{STAFF_AUTH}/me", headers=access)).status_code == 401

    refresh = {"refresh_token": tokens["refresh_token"]}
    assert (await client.post(f"{STAFF_AUTH}/refresh", json=refresh)).status_code == 401
    assert (await client.post(f"{CUSTOMER_AUTH}/refresh", json=refresh)).status_code == 200

    next_challenge, next_code = await start_otp(client, sender)
    repeat = await client.post(
        f"{CUSTOMER_AUTH}/otp/confirm",
        json={
            "challenge_id": next_challenge,
            "code": next_code,
        },
    )
    assert repeat.status_code == 200
    assert await database_connection.scalar(select(func.count()).select_from(CustomerProfile)) == 1
    assert await database_connection.scalar(select(UserRole.role_code)) == "CUSTOMER"
    stored_codes = (
        await database_connection.scalars(select(CustomerOtpChallenge.code_digest))
    ).all()
    assert code not in stored_codes and next_code not in stored_codes


async def test_customer_otp_rejects_replaced_exhausted_expired_and_unsent_codes(
    otp_client: tuple[AsyncClient, TestSender], database_connection: AsyncConnection
) -> None:
    client, sender = otp_client
    first, first_code = await start_otp(client, sender)
    second, second_code = await start_otp(client, sender)

    async def confirm(challenge: str, code: str) -> int:
        result = await client.post(
            f"{CUSTOMER_AUTH}/otp/confirm",
            json={
                "challenge_id": challenge,
                "code": code,
            },
        )
        return result.status_code

    assert await confirm(first, first_code) == 401
    wrong_code = "000000" if second_code != "000000" else "000001"
    for _ in range(5):
        assert await confirm(second, wrong_code) == 401
    assert await confirm(second, second_code) == 401

    third, third_code = await start_otp(client, sender)
    await database_connection.execute(
        update(CustomerOtpChallenge)
        .where(CustomerOtpChallenge.id == UUID(third))
        .values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
    )
    assert await confirm(third, third_code) == 401

    sender.fail = True
    failed = await client.post(f"{CUSTOMER_AUTH}/otp", json={"phone_e164": PHONE})
    assert failed.status_code == 503
    unsent = await database_connection.scalar(
        select(CustomerOtpChallenge.id).where(CustomerOtpChallenge.sent_at.is_(None))
    )
    assert unsent is not None
    assert await confirm(str(unsent), "000000") == 401
    assert await database_connection.scalar(select(func.count()).select_from(CustomerProfile)) == 0


async def test_customer_otp_requires_live_sender_configuration() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.post(f"{CUSTOMER_AUTH}/otp", json={"phone_e164": PHONE})
    assert response.status_code == 503


async def test_concurrent_otp_and_refresh_each_have_one_winner(
    concurrent_sessions: Callable[[], AbstractAsyncContextManager[AsyncSession]],
) -> None:
    secret = uuid4().bytes + uuid4().bytes
    async with concurrent_sessions() as db:
        challenge, code = await create_challenge(db, PHONE, secret)
        challenge_id = challenge.id
        assert await mark_sent(db, challenge_id)

    async def verify() -> SessionTokens | None:
        async with concurrent_sessions() as db:
            return await verify_challenge(db, challenge_id, code, secret)

    logged_in = [tokens for tokens in await gather(verify(), verify()) if tokens is not None]
    assert len(logged_in) == 1

    async def refresh() -> SessionTokens | None:
        async with concurrent_sessions() as db:
            return await rotate_tokens(db, logged_in[0].refresh_token, "CUSTOMER")

    rotated = [tokens for tokens in await gather(refresh(), refresh()) if tokens is not None]
    assert len(rotated) == 1
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CustomerProfile)) == 1
        assert await resolve_actor(db, rotated[0].access_token, "CUSTOMER") is None

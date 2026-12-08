"""Opt-in loopback fixture for the Flutter wire test. Never mounted by app.main."""

import asyncio
import os
from uuid import UUID, uuid4

import pytest
import uvicorn
from fastapi import FastAPI, HTTPException
from pydantic import SecretStr
from sqlalchemy import select
from test_business_operations import approve_invoice_policy, prove_delivery
from test_commerce_foundation import ScopedSessions, Shop, capture_notice, good, payment_webhook
from test_commerce_foundation import payment_secret as commerce_payment_secret
from test_commerce_foundation import scenario as commerce_scenario
from test_commerce_foundation import shop as commerce_shop
from test_customer_otp import TestSender
from test_fulfilment import delivery_codes as test_delivery_codes
from test_fulfilment import delivery_post, dispatch_bag, packed_with_rider
from test_fulfilment import picker as test_picker
from test_fulfilment import rider as test_rider

from app.core.config import settings
from app.main import app
from app.modules.identity.customer_otp import get_otp_sender
from app.modules.notifications.models import NotificationRecord, OutboxEvent
from app.modules.notifications.providers import LocalSmsProvider
from app.modules.notifications.worker import send_notifications
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentAttempt

scenario = commerce_scenario
shop = commerce_shop
payment_secret = commerce_payment_secret
picker = test_picker
rider = test_rider
delivery_codes = test_delivery_codes


async def test_serve_customer_fixture(
    shop: Shop,
    payment_secret: str,
    picker: UUID,
    rider: UUID,
    delivery_codes,
    monkeypatch: pytest.MonkeyPatch,
):
    assert os.getenv("WHITE_CLOUD_CUSTOMER_E2E") == "true"
    assert settings.app_env == "test"
    sender = TestSender()
    monkeypatch.setattr(settings, "customer_otp_secret", SecretStr(uuid4().hex + uuid4().hex))
    previous_actor = shop.scenario.actor
    shop.scenario.actor = shop.scenario.admin
    try:
        good(
            await delivery_post(
                shop,
                "/v1/admin/notification-templates",
                {
                    "event_type": "ORDER_CONFIRMED",
                    "channel": "SMS",
                    "template_ref": "approved_order_confirmation_fixture",
                    "expected_revision": 0,
                },
            ),
            201,
        )
    finally:
        shop.scenario.actor = previous_actor
    app.dependency_overrides[get_otp_sender] = lambda: sender
    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    checked = asyncio.Event()

    @fixture.get("/__customer_test__/otp/{challenge_id}")
    async def otp(challenge_id: UUID):
        code = sender.codes.get(str(challenge_id))
        if code is None:
            raise HTTPException(404)
        return {"code": code}

    @fixture.post("/__customer_test__/capture/{order_id}")
    async def capture(order_id: UUID):
        async with shop.sessions() as db:
            order = await db.get(Order, order_id)
            attempt = await db.scalar(
                select(PaymentAttempt).where(PaymentAttempt.order_id == order_id)
            )
        assert order is not None and attempt is not None
        notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
        good(await payment_webhook(shop, notice, payment_secret), 202)
        assert await send_notifications(ScopedSessions(shop.sessions), LocalSmsProvider()) == 1
        async with shop.sessions() as db:
            submission = (
                await db.execute(
                    select(OutboxEvent.state, NotificationRecord.state, NotificationRecord.provider)
                    .join(NotificationRecord, NotificationRecord.event_id == OutboxEvent.id)
                    .where(
                        OutboxEvent.aggregate_id == order_id,
                        OutboxEvent.event_type == "ORDER_CONFIRMED",
                    )
                )
            ).one()
        assert tuple(submission) == ("DONE", "SUBMITTED", "local")
        return {"confirmed": True, "notification_submitted": True}

    @fixture.post("/__customer_test__/deliver/{order_id}")
    async def deliver(order_id: UUID):
        route, body, bag = await packed_with_rider(
            shop, payment_secret, picker, rider, {"id": str(order_id)}
        )
        await dispatch_bag(shop, route, body, bag)
        await prove_delivery(shop, route, delivery_codes)
        await approve_invoice_policy(shop)
        shop.scenario.actor = shop.scenario.checker
        prefix = f"/v1/manager/stores/{shop.scenario.store}/orders"
        good(await delivery_post(shop, f"{prefix}/{order_id}/invoice"), 201)
        return {"delivered": True}

    @fixture.post("/__customer_test__/completed")
    async def completed():
        checked.set()
        return {"ok": True}

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        native = os.getenv("WHITE_CLOUD_NATIVE_E2E") == "true"
        await asyncio.wait_for(checked.wait(), timeout=600 if native else 180)
    finally:
        server.should_exit = True
        await task
        app.dependency_overrides.pop(get_otp_sender, None)

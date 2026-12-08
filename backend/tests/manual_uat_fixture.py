import os
from collections import deque
from datetime import UTC, datetime
from secrets import compare_digest, token_hex
from uuid import UUID

import uvicorn
from cryptography.fernet import Fernet
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse
from manual_uat_groceries import GROCERIES, seed_groceries
from pydantic import SecretStr
from pyotp import parse_uri
from redis.asyncio import Redis
from sqlalchemy import select
from test_business_operations import approve_invoice_policy
from test_commerce_foundation import capture_notice, payment_webhook
from test_commerce_foundation import scenario as scenario
from test_commerce_foundation import shop as shop
from test_staff_auth import PASSWORD

from app.core.config import settings
from app.main import app
from app.modules.delivery import proof
from app.modules.identity import login_limits
from app.modules.identity.authorization import RoleCode
from app.modules.identity.customer_otp import get_otp_sender
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.router import get_staff_actor
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentAttempt

OPERATOR_PORT = os.getenv("WHITE_CLOUD_MANUAL_UAT_PORT", "18051")
OPERATOR_ORIGIN = f"http://127.0.0.1:{OPERATOR_PORT}"
OPERATOR_HOST = f"127.0.0.1:{OPERATOR_PORT}"
HEADERS = {
    "Cache-Control": "no-store",
    "X-Frame-Options": "DENY",
    "Content-Security-Policy": "default-src 'none'; form-action 'self'; base-uri 'none'",
}


class Inbox:
    def __init__(self, label, messages):
        self.label = label
        self.messages = messages

    async def send_code(self, *, phone_e164, code, message_id):
        if phone_e164 not in {"+919810000001", "+919810000002"}:
            return
        self.messages.appendleft((self.label, phone_e164, code, datetime.now(UTC)))


async def test_serve_manual_uat(shop, monkeypatch):
    assert os.getenv("WHITE_CLOUD_MANUAL_UAT") == "true"
    assert settings.app_env == "test"
    secret = token_hex(32)
    monkeypatch.setattr(settings, "checkout_payment_provider", "local")
    monkeypatch.setattr(settings, "checkout_payment_webhook_secret", SecretStr(secret))
    monkeypatch.setattr(settings, "customer_otp_secret", SecretStr(token_hex(32)))
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    monkeypatch.setattr(settings, "delivery_otp_secret", SecretStr(token_hex(32)))
    monkeypatch.setattr(settings, "assisted_checkout_enabled", True)
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [shop.scenario.store])

    await approve_invoice_policy(shop)
    await seed_groceries(shop, secret)
    enrollments = {}
    async with shop.sessions() as db:
        for name, role in {
            "receiver.workflow": RoleCode.RECEIVER,
            "picker_packer.workflow": RoleCode.PICKER_PACKER,
            "rider.workflow": RoleCode.RIDER,
            "manager.workflow": RoleCode.MANAGER,
            "call_desk_agent.workflow": RoleCode.CALL_DESK_AGENT,
            "manager.system-web": RoleCode.MANAGER,
            "super.system-web": RoleCode.SUPER_ADMIN,
        }.items():
            enrollments[name] = await provision_staff(
                db,
                login_name=name,
                employee_code=name.upper(),
                display_name=name,
                password=PASSWORD,
                role=role,
                store_id=None if role == RoleCode.SUPER_ADMIN else shop.scenario.store,
            )

    messages = deque(maxlen=24)
    monkeypatch.delitem(app.dependency_overrides, get_staff_actor)
    monkeypatch.setitem(
        app.dependency_overrides, get_otp_sender, lambda: Inbox("Customer sign-in", messages)
    )
    monkeypatch.setitem(
        app.dependency_overrides, proof.get_delivery_otp_sender, lambda: Inbox("Delivery", messages)
    )

    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    form_secret = token_hex(32)

    @fixture.get("/__uat__/inbox")
    async def inbox(request: Request):
        if request.headers.get("host") != OPERATOR_HOST:
            raise HTTPException(404)
        now = datetime.now(UTC)
        codes = {
            name: parse_uri(value.authenticator_uri).now()
            for name, value in enrollments.items()
            if value.authenticator_uri
        }
        rows = "".join(
            f'<li data-login="{name}">{name} <strong>{code}</strong></li>'
            for name, code in codes.items()
        )
        sms = "".join(
            f"<li>{label} · {phone} · <strong>{code}</strong> · {created:%H:%M:%S} UTC</li>"
            for label, phone, code, created in messages
            if (now - created).total_seconds() < 600
        )
        async with shop.sessions() as db:
            attempts = (
                await db.execute(
                    select(PaymentAttempt.id, Order.payable_paise)
                    .join(Order, Order.id == PaymentAttempt.order_id)
                    .where(PaymentAttempt.state == "OPEN", PaymentAttempt.expires_at > now)
                    .order_by(PaymentAttempt.created_at.desc())
                    .limit(20)
                )
            ).all()
        forms = "".join(
            f'<form method="post" action="/__uat__/capture/{attempt}">'
            f'<input type="hidden" name="token" value="{form_secret}">'
            f"<button>Simulate payment ₹{amount / 100:.2f}</button> {attempt}</form>"
            for attempt, amount in attempts
        )
        barcodes = "".join(f"<li>{entry.name} · DEMO-{entry.code}</li>" for entry in GROCERIES)
        return HTMLResponse(
            '<!doctype html><html lang="en"><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            "<title>White Cloud Test Inbox</title><main>"
            "<h1>White Cloud Test Inbox</h1>"
            '<p><a href="/__uat__/inbox">Refresh codes and payments</a></p>'
            "<h2>Customer and delivery OTPs</h2>"
            f"<ul>{sms or '<li>No recent test messages</li>'}</ul>"
            f"<h2>Staff and Admin MFA</h2><p>Codes rotate every 30 seconds.</p><ul>{rows}</ul>"
            f"<h2>Sample internal barcodes</h2><ul>{barcodes}</ul>"
            "<h2>Simulated payments</h2>"
            "<p>Create a payment attempt in the Customer app, then refresh this page. "
            "Click the matching payment here and return to the order in the app.</p>"
            f"{forms or '<p>No open payment attempts</p>'}</main></html>",
            headers=HEADERS,
        )

    @fixture.post("/__uat__/capture/{attempt_id}")
    async def capture(attempt_id: UUID, request: Request):
        if (
            request.headers.get("origin") != OPERATOR_ORIGIN
            or request.headers.get("host") != OPERATOR_HOST
        ):
            raise HTTPException(403)
        if not compare_digest(await request.body(), f"token={form_secret}".encode()):
            raise HTTPException(403)
        async with shop.sessions() as db:
            attempt = await db.get(PaymentAttempt, attempt_id)
            if not attempt or attempt.state != "OPEN" or attempt.expires_at <= datetime.now(UTC):
                raise HTTPException(409, "Refresh the inbox to show open payments.")
            order = await db.get(Order, attempt.order_id)
        notice = capture_notice(
            {"id": str(attempt_id)}, order.payable_paise, payment_id=f"pay_{attempt_id.hex}"
        )
        response = await payment_webhook(shop, notice, secret)
        if response.status_code != 202:
            raise HTTPException(502, "The test payment was declined.")
        return RedirectResponse("/__uat__/inbox", status_code=303, headers=HEADERS)

    fixture.mount("/", app)
    async with Redis.from_url("redis://redis-test:6379/8") as redis:
        monkeypatch.setattr(login_limits, "login_redis", redis)
        server = uvicorn.Server(
            uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
        )
        await server.serve()

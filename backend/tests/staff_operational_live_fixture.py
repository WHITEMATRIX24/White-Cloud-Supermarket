"""Opt-in local Staff client workflow fixture with real roles and deterministic adapters."""

import asyncio
import os
from base64 import b64encode
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager, asynccontextmanager, closing
from datetime import UTC, date, datetime, timedelta
from io import BytesIO
from uuid import UUID, uuid4

import pytest
import uvicorn
from conftest import migration_config
from cryptography.fernet import Fernet
from fastapi import FastAPI, HTTPException
from PIL import Image
from pydantic import BaseModel, SecretStr
from pyotp import parse_uri
from sqlalchemy import func, select, text
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine
from sqlalchemy.pool import NullPool
from sqlalchemy.schema import CreateSchema, DropSchema
from test_business_operations import approve_invoice_policy
from test_commerce_foundation import (
    ScopedSessions,
    Shop,
    _another_lot,
    capture_notice,
    good,
    payment_webhook,
)
from test_commerce_foundation import payment_secret as payment_secret
from test_commerce_foundation import scenario as scenario
from test_commerce_foundation import shop as shop
from test_customer_otp import TestSender
from test_staff_auth import PASSWORD

from alembic import command
from app.core.config import settings
from app.core.problems import CommandProblem
from app.main import app
from app.modules.assisted_orders import router as assisted_router
from app.modules.assisted_orders import service as assisted_service
from app.modules.assisted_orders.maintenance import deliver_payment_links
from app.modules.customer_support.models import SupportCase
from app.modules.delivery import proof, upi
from app.modules.delivery.models import DispatchLine
from app.modules.delivery.proof_models import DeliveryProof, DoorPayment
from app.modules.delivery.returns_models import CashSettlement, CashSettlementItem, ReturnReceipt
from app.modules.delivery_capacity import service as capacity_service
from app.modules.identity.authorization import RoleCode
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.customer_otp import get_otp_sender
from app.modules.identity.models import User, UserRole
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.router import get_staff_actor
from app.modules.identity.staff_models import AuthSession
from app.modules.ingestion import evidence
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.inventory.integrity_models import ReconciliationRun
from app.modules.inventory.models import Bin, Lot
from app.modules.invoicing.models import Invoice
from app.modules.notifications.models import (
    NotificationAttempt,
    NotificationRecord,
    NotificationTemplate,
    OutboxEvent,
)
from app.modules.notifications.providers import FailingSmsProvider, LocalSmsProvider
from app.modules.notifications.worker import send_notifications
from app.modules.orders import carts as carts_module
from app.modules.orders import checkout as checkout_module
from app.modules.orders import lifecycle as lifecycle_module
from app.modules.orders import quotes as quotes_module
from app.modules.orders import router as orders_router
from app.modules.orders.models import Order
from app.modules.payments import admin_router as payments_admin_router
from app.modules.payments import reconciliation as payments_reconciliation
from app.modules.payments import refunds as payments_refunds
from app.modules.payments import service as payments_service
from app.modules.payments.models import (
    PaymentAttempt,
    PaymentCapture,
    PaymentReconciliation,
    RefundAttempt,
    RefundRequest,
)
from app.modules.payments.providers import DynamicUpiCapture, DynamicUpiQr, LocalHostedProvider
from app.modules.payments.refunds import process_refunds
from app.modules.platform.models import Store
from app.modules.taxation.models import DeliveryTaxProfile
from app.worker.celery_app import celery_app


class SubmittedSystemDraft(BaseModel):
    draft: UUID
    version: UUID
    label: UUID
    photo: UUID
    source: UUID
    lot_evidence: UUID


class SystemSetup(BaseModel):
    store: UUID
    postal_code: str
    enrollment_code: str


class AcceptanceUpi:
    def __init__(self) -> None:
        self.amounts: dict[str, int] = {}
        self.captured: set[str] = set()
        self.fail_lookup: str | None = None

    async def create_fixed_qr(
        self, collection_reference: UUID, amount_paise: int, expires_at: datetime
    ) -> DynamicUpiQr:
        qr_id = str(collection_reference)
        self.amounts[qr_id] = amount_paise
        return DynamicUpiQr(qr_id, "https://example.invalid/acceptance-qr", expires_at)

    async def lookup_qr_capture(self, qr_id: str) -> DynamicUpiCapture | None:
        if self.fail_lookup is not None:
            raise CommandProblem(503, self.fail_lookup)
        if qr_id not in self.captured:
            return None
        return DynamicUpiCapture(
            qr_id=qr_id,
            payment_id=f"local-{qr_id}",
            amount_paise=self.amounts[qr_id],
            currency="INR",
        )


class AcceptanceLinkSender:
    def __init__(self) -> None:
        self.sent: list[tuple[str, str, UUID]] = []

    async def submit(self, phone: str, hosted_url: str, message_id: UUID) -> None:
        self.sent.append((phone, hosted_url, message_id))


@pytest.fixture
async def concurrent_sessions() -> AsyncIterator[
    Callable[[], AbstractAsyncContextManager[AsyncSession]]
]:
    database_url = os.getenv("TEST_DATABASE_URL")
    if not database_url:
        pytest.skip("Set TEST_DATABASE_URL to run PostgreSQL integration tests")

    if os.getenv("WHITE_CLOUD_SYSTEM_SCENARIO", "").strip().upper() == "M":
        expected_db = "postgresql+asyncpg://integration_test:integration_test_only@db-test:5432/white_cloud_test"
        assert os.getenv("APP_ENV") == "test"
        assert make_url(database_url) == make_url(expected_db)
        engine = create_async_engine(database_url, poolclass=NullPool)
        try:
            async with engine.begin() as connection:
                assert (await connection.scalar(select(func.count()).select_from(Store))) == 0

            @asynccontextmanager
            async def scoped_session() -> AsyncIterator[AsyncSession]:
                async with AsyncSession(bind=engine, expire_on_commit=False) as session:
                    yield session
                    await session.commit()

            yield scoped_session
        finally:
            await engine.dispose()
        return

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


async def test_serve_operational_fixture(
    shop: Shop, payment_secret: str, monkeypatch: pytest.MonkeyPatch
):
    assert os.getenv("WHITE_CLOUD_STAFF_E2E") == "true"
    assert settings.app_env == "test"
    system = os.getenv("WHITE_CLOUD_SYSTEM_E2E") == "true"
    assisted = os.getenv("WHITE_CLOUD_ASSISTED_E2E") == "true"
    system_scenario = os.getenv("WHITE_CLOUD_SYSTEM_SCENARIO", "").strip().upper()
    assert not assisted or system
    assert not system_scenario or system
    coordinated_pair = assisted or system_scenario in {
        "E",
        "F",
        "G",
        "H",
        "I",
        "K",
        "L",
        "M",
        "N",
    }
    store = shop.scenario.store
    monkeypatch.setattr(settings, "assisted_checkout_enabled", True)
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [store])
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    monkeypatch.setattr(
        settings, "delivery_otp_secret", SecretStr("isolated-staff-wire-otp-secret-only")
    )
    if system:
        assert settings.s3_bucket == "white-cloud-system-test"
        with closing(evidence._storage_client()) as storage:
            storage.head_bucket(Bucket=settings.s3_bucket)
    else:
        objects = {}
        monkeypatch.setattr(
            evidence, "_private_put", lambda key, mime, data: objects.update({key: data})
        )
        monkeypatch.setattr(evidence, "_get_object", objects.__getitem__)

    codes = {}
    image = BytesIO()
    Image.new("RGB", (2, 2), "white").save(image, format="PNG")

    class Sender:
        async def send_code(self, *, phone_e164, code, message_id):
            assert phone_e164 == "+919810000001"
            codes[str(message_id)] = code

    await shop.address()
    native = os.getenv("WHITE_CLOUD_NATIVE_E2E") == "true"
    if native and not system:
        from test_fulfilment import order_to_pick

        await order_to_pick(shop, payment_secret)
    enrollments = {}
    customer_codes = TestSender()
    browser_manager = None
    browser_super = None
    system_order = None
    observed = False
    staff_done = False
    customer_done = False
    admin_done = system_scenario not in {"L", "M", "N"}
    staff_evidence = None
    system_draft = None
    system_lot = None
    approved = False
    published = False
    system_setup = None
    system_case = None
    assisted_orders: dict[str, UUID] = {}
    assisted_observations: set[tuple[str, str]] = set()
    assisted_links: list[dict[str, object]] = []
    local_upi = AcceptanceUpi()
    link_sender = AcceptanceLinkSender()
    if assisted or system_scenario == "N":
        monkeypatch.setitem(
            app.dependency_overrides,
            upi.get_dynamic_upi_provider,
            lambda: local_upi,
        )
    if assisted:
        monkeypatch.setattr(settings, "assisted_sms_local_enabled", True)
    if system:
        if system_scenario == "M":
            payment_secret = "isolated-system-test-payment-only"
            monkeypatch.setattr(
                settings, "checkout_payment_webhook_secret", SecretStr(payment_secret)
            )
            monkeypatch.setattr(
                checkout_module,
                "hold_minutes",
                lambda channel: 0.4 if channel == "APP" else 30,
            )
            monkeypatch.setattr(settings, "checkout_late_payment_grace_minutes", 0)
            async with shop.sessions() as db:
                assert await db.scalar(text("SELECT current_schema()")) == "public"
        monkeypatch.setattr(settings, "customer_otp_secret", SecretStr(uuid4().hex + uuid4().hex))
        monkeypatch.setattr(settings, "payment_manager_refund_limit_paise", 400)
        monkeypatch.setitem(app.dependency_overrides, get_otp_sender, lambda: customer_codes)
        await approve_invoice_policy(shop)
        earlier_lot = (
            await _another_lot(shop, expiry_days=5, mrp=5000, qty=1, release=True)
            if system_scenario == "G"
            else None
        )
        m_expired_lot = (
            await _another_lot(shop, expiry_days=5, mrp=5000, qty=2, release=True)
            if system_scenario == "M"
            else None
        )
    else:
        m_expired_lot = None
    async with shop.sessions() as db:
        transfer_bin = Bin(store_id=store, code="COUNT-TRANSIT")
        db.add(transfer_bin)
        await db.flush()
        transfer_bin_id = transfer_bin.id
        for role in (
            RoleCode.RECEIVER,
            RoleCode.PICKER_PACKER,
            RoleCode.RIDER,
            RoleCode.MANAGER,
            RoleCode.CALL_DESK_AGENT,
        ):
            enrollments[role.value] = await provision_staff(
                db,
                store_id=store,
                login_name=f"{role.value.lower()}.workflow",
                employee_code=f"WIRE-{role.value}",
                display_name=role.value,
                role=role,
                password=PASSWORD,
            )
        if system:
            browser_manager = await provision_staff(
                db,
                store_id=store,
                login_name="manager.system-web",
                employee_code="SYSTEM-WEB",
                display_name="System Admin Manager",
                role=RoleCode.MANAGER,
                password=PASSWORD,
            )
            browser_super = await provision_staff(
                db,
                login_name="super.system-web",
                employee_code="SYSTEM-SUPER",
                display_name="System Super Admin",
                role=RoleCode.SUPER_ADMIN,
                password=PASSWORD,
            )
            setup_tax_profile = await db.scalar(select(DeliveryTaxProfile.id).limit(1))
    monkeypatch.delitem(app.dependency_overrides, get_staff_actor)
    monkeypatch.setitem(app.dependency_overrides, proof.get_delivery_otp_sender, Sender)
    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    done = asyncio.Event()

    @fixture.get("/__staff_test__/context")
    async def context():
        manager = enrollments["MANAGER"]
        return {
            "manager_code": parse_uri(manager.authenticator_uri).now(),
            "rider_id": enrollments["RIDER"].user_id,
            "store": store,
            "other": shop.scenario.other_store,
            "category": shop.scenario.category,
            "evidence": shop.scenario.evidence,
            "lot": shop.scenario.lot,
            "bin": shop.scenario.bin_id,
            "transfer_bin": transfer_bin_id,
            "png": b64encode(image.getvalue()).decode(),
        }

    @fixture.get("/__staff_test__/otp/{challenge}")
    async def otp(challenge: UUID):
        return {"code": codes[str(challenge)]}

    @fixture.get("/__staff_test__/records")
    async def records():
        async with shop.sessions() as db:
            lot = await db.get(Lot, shop.scenario.lot)
            rows = await db.execute(select(Order.public_ref, Order.status))
            return {
                "orders": dict(rows.all()),
                "physical": lot.physical_on_hand,
                "sellable": lot.sellable_on_hand,
                "blocked": lot.blocked_on_hand,
                "dispatches": await db.scalar(select(func.count()).select_from(DispatchLine)),
                "proofs": await db.scalar(select(func.count()).select_from(DeliveryProof)),
                "payments": await db.scalar(select(func.count()).select_from(DoorPayment)),
                "returns": await db.scalar(select(func.count()).select_from(ReturnReceipt)),
            }

    @fixture.post("/__staff_test__/completed")
    async def completed():
        nonlocal staff_done
        staff_done = True
        if not system or (coordinated_pair and customer_done and admin_done):
            done.set()
        return {"ok": True}

    @fixture.post("/__staff_test__/reconcile")
    async def reconcile():
        await shop.sweep()
        return {"ok": True}

    if system:

        @fixture.get("/__system__/state")
        async def system_state():
            async with shop.sessions() as db:
                invoice = await db.scalar(
                    select(Invoice.id).where(Invoice.order_id == system_order)
                )
                lot = await db.get(Lot, shop.scenario.lot)
                return {
                    "order": system_order,
                    "observed": observed,
                    "invoiced": invoice is not None,
                    "store": store,
                    "physical": lot.physical_on_hand,
                    "sellable": lot.sellable_on_hand,
                    "evidence": staff_evidence,
                    "draft": system_draft,
                    "lot": system_lot,
                    "product_approved": approved,
                    "product_published": published,
                    "support_case": system_case,
                }

        @fixture.post("/__system__/draft")
        async def submitted_draft(body: SubmittedSystemDraft):
            nonlocal system_draft
            system_draft = body
            return {"ok": True}

        @fixture.post("/__system__/lot/{lot_id}")
        async def received_lot(lot_id: UUID):
            nonlocal system_lot
            async with shop.sessions() as db:
                lot = await db.get(Lot, lot_id)
                assert lot and lot.store_id == store and lot.blocked_on_hand == 2
                assert lot.product_version_id == system_draft.version
            system_lot = lot_id
            return {"ok": True}

        @fixture.post("/__system__/product/{stage}")
        async def product_stage(stage: str):
            nonlocal approved, published
            if stage == "approved" and system_draft:
                approved = True
            elif stage == "published" and system_lot:
                published = True
            else:
                raise HTTPException(409)
            return {"ok": True}

        @fixture.post("/__system__/evidence/{evidence_id}")
        async def verified_evidence(evidence_id: UUID):
            nonlocal staff_evidence
            async with shop.sessions() as db:
                record = await db.get(EvidenceObject, evidence_id)
                assert record and record.store_id == store
                assert await evidence.download(record) == image.getvalue()
            staff_evidence = evidence_id
            return {"verified": True}

        @fixture.get("/__system__/admin")
        async def admin_login():
            return {
                "code": parse_uri(browser_manager.authenticator_uri).now(),
                "super_code": parse_uri(browser_super.authenticator_uri).now(),
                "tax_profile": setup_tax_profile,
            }

        if assisted:

            @fixture.post("/__assisted_test__/{mode}/placed/{reference}")
            async def register_assisted(mode: str, reference: str):
                if mode not in {"hosted", "cash", "upi"} or mode in assisted_orders:
                    raise HTTPException(409)
                async with shop.sessions() as db:
                    order = await db.scalar(
                        select(Order).where(Order.public_ref == reference, Order.store_id == store)
                    )
                    assert order and order.channel == "PHONE"
                    assert order.status == ("PENDING_PAYMENT" if mode == "hosted" else "CONFIRMED")
                    assisted_orders[mode] = order.id
                if mode == "hosted":
                    provider = LocalHostedProvider(payment_secret)
                    assert (
                        await deliver_payment_links(
                            ScopedSessions(shop.sessions), provider, link_sender
                        )
                        == 1
                    )
                    assert (
                        await deliver_payment_links(
                            ScopedSessions(shop.sessions), provider, link_sender
                        )
                        == 0
                    )
                    assert len(link_sender.sent) == 1
                    phone, hosted_url, message_id = link_sender.sent[0]
                    assert phone == "+919810000001"
                    async with shop.sessions() as db:
                        attempt_id = await db.scalar(
                            select(PaymentAttempt.id)
                            .where(PaymentAttempt.order_id == assisted_orders[mode])
                            .order_by(PaymentAttempt.created_at.desc())
                        )
                    assisted_links.append(
                        {
                            "phone": phone,
                            "hosted_url": hosted_url,
                            "message_id": str(message_id),
                            "attempt_id": str(attempt_id),
                        }
                    )
                return {"id": assisted_orders[mode]}

            @fixture.get("/__assisted_test__/hosted/link")
            async def assisted_hosted_link():
                if not assisted_links:
                    raise HTTPException(404)
                return assisted_links[0]

            @fixture.get("/__assisted_test__/orders")
            async def assisted_progress():
                async with shop.sessions() as db:
                    rows = {}
                    for mode, identifier in assisted_orders.items():
                        order = await db.get(Order, identifier)
                        settlement = (
                            await db.execute(
                                select(CashSettlement.id, CashSettlement.state)
                                .join(
                                    CashSettlementItem,
                                    CashSettlementItem.settlement_id == CashSettlement.id,
                                )
                                .where(CashSettlementItem.order_id == identifier)
                            )
                        ).one_or_none()
                        rows[mode] = {
                            "id": identifier,
                            "reference": order.public_ref,
                            "state": order.status,
                            "store": order.store_id,
                            "rider": enrollments["RIDER"].user_id,
                            "settlement": (
                                {"id": settlement.id, "state": settlement.state}
                                if settlement
                                else None
                            ),
                            "observed": all(
                                (mode, client) in assisted_observations
                                for client in ("customer", "admin")
                            ),
                        }
                return rows

            @fixture.post("/__assisted_test__/{mode}/observed/{client}")
            async def observed_assisted(mode: str, client: str):
                if mode not in assisted_orders or client not in {"customer", "admin"}:
                    raise HTTPException(409)
                assisted_observations.add((mode, client))
                return {"ok": True}

            @fixture.post("/__assisted_test__/upi/{session}/captured")
            async def capture_upi(session: UUID):
                if str(session) not in local_upi.amounts:
                    raise HTTPException(404)
                local_upi.captured.add(str(session))
                return {"ok": True}

        @fixture.post("/__system__/setup")
        async def setup_ready(payload: SystemSetup):
            nonlocal system_setup
            system_setup = payload
            return {"ok": True}

        @fixture.get("/__system__/setup")
        async def setup_state():
            return system_setup

        @fixture.post("/__system__/observed/{order_id}")
        async def order_seen(order_id: UUID):
            nonlocal observed
            if system_order != order_id:
                raise HTTPException(409)
            observed = True
            return {"ok": True}

        @fixture.post("/__system__/case/{case_id}")
        async def customer_case_ready(case_id: UUID):
            nonlocal system_case
            async with shop.sessions() as db:
                case = await db.get(SupportCase, case_id)
                if case is None or case.order_id != system_order:
                    raise HTTPException(409)
            system_case = case_id
            return {"ok": True}

        @fixture.post("/__system__/process-refund")
        async def settle_local_refund():
            if system_case is None:
                raise HTTPException(409)
            applied = await process_refunds(
                ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
            )
            return {"applied": applied}

        @fixture.get("/__customer_test__/otp/{challenge}")
        async def customer_otp(challenge: UUID):
            code = customer_codes.codes.get(str(challenge))
            if not code:
                raise HTTPException(404)
            return {"code": code}

        @fixture.post("/__customer_test__/capture/{order_id}")
        async def capture(order_id: UUID, attempt_id: UUID | None = None):
            nonlocal system_order
            async with shop.sessions() as db:
                order = await db.get(Order, order_id)
                query = select(PaymentAttempt).where(PaymentAttempt.order_id == order_id)
                if attempt_id is not None:
                    query = query.where(PaymentAttempt.id == attempt_id)
                else:
                    query = query.order_by(
                        PaymentAttempt.created_at.desc(),
                        PaymentAttempt.id.desc(),
                    )
                attempt = await db.scalar(query.limit(1))
                assert order and attempt
                notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
            good(await payment_webhook(shop, notice, payment_secret), 202)
            async with shop.sessions() as db:
                event = await db.scalar(
                    select(OutboxEvent.id).where(
                        OutboxEvent.aggregate_id == order_id,
                        OutboxEvent.event_type == "ORDER_CONFIRMED",
                    )
                )
                assert event is not None
            system_order = order_id
            return {"confirmed": True, "notification_enqueued": True}

        @fixture.post("/__customer_test__/completed")
        async def finish_system():
            nonlocal customer_done
            customer_done = True
            if (not coordinated_pair or staff_done) and admin_done:
                done.set()
            return {"ok": True}

        if system_scenario in {"E", "F"}:
            clock_now = [shop.at]

            class FixtureClock(datetime):
                @classmethod
                def now(cls, tz=None):
                    value = clock_now[0]
                    if tz is None:
                        return value.replace(tzinfo=None)
                    return value.astimezone(tz)

            for mod in (
                carts_module,
                quotes_module,
                checkout_module,
                lifecycle_module,
                orders_router,
                capacity_service,
                assisted_service,
                assisted_router,
                payments_service,
                payments_refunds,
                payments_reconciliation,
                payments_admin_router,
            ):
                monkeypatch.setattr(mod, "datetime", FixtureClock)
            monkeypatch.setattr(settings, "assisted_hold_minutes", settings.checkout_hold_minutes)

        if system_scenario == "E":
            waiters: dict[str, list[asyncio.Future[None]]] = {}
            filler_orders: list[dict[str, object]] = []
            e_state: dict[str, object] = {
                "store": str(store),
                "stock": {},
                "capacity": {},
                "expiry": {},
                "closure": {},
                "observed_admin": False,
            }

            class ScenarioERecord(BaseModel):
                status: int | None = None
                order_id: str | None = None
                reference: str | None = None
                code: str | None = None
                window_start: str | None = None
                window_end: str | None = None
                sweep_count: int | None = None

            @fixture.post("/__scenario_e__/barrier/{name}")
            async def e_barrier(name: str, parties: int = 2):
                group = waiters.setdefault(name, [])
                if len(group) + 1 >= parties:
                    for fut in group:
                        if not fut.done():
                            fut.set_result(None)
                    group.clear()
                    return {"released": True}
                fut = asyncio.get_running_loop().create_future()
                group.append(fut)
                await asyncio.wait_for(fut, timeout=120)
                return {"released": True}

            @fixture.post("/__scenario_e__/record/{case}/{actor}")
            async def e_record(case: str, actor: str, body: ScenarioERecord):
                if case not in {"stock", "capacity", "expiry", "closure"}:
                    raise HTTPException(404)
                payload = body.model_dump(exclude_none=True)
                if body.reference and not body.order_id:
                    async with shop.sessions() as db:
                        order_id = await db.scalar(
                            select(Order.id).where(Order.public_ref == body.reference)
                        )
                        if order_id:
                            payload["order_id"] = str(order_id)
                bucket = e_state[case]
                assert isinstance(bucket, dict)
                bucket[actor] = payload
                return bucket

            @fixture.post("/__scenario_e__/prepare-capacity")
            async def e_prepare_capacity():
                for _ in range(3):
                    q = await shop.quote(1, customer=0)
                    placed = good(await shop.place(q, customer=0), 201)
                    filler_orders.append(placed)
                async with shop.sessions() as db:
                    lot = await db.get(Lot, shop.scenario.lot)
                    assert lot and lot.sellable_on_hand >= 2
                    return {"sellable": lot.sellable_on_hand, "remaining_orders": 1}

            @fixture.post("/__scenario_e__/prepare-expiry")
            async def e_prepare_expiry():
                while filler_orders:
                    order = filler_orders.pop()
                    good(
                        await shop.request(
                            "POST",
                            f"/orders/{order['id']}/cancel",
                            {"expected_revision": order["revision"]},
                            customer=0,
                        )
                    )
                return {"released": 3}

            @fixture.post("/__scenario_e__/advance-clock/{minutes}")
            async def e_advance(minutes: int):
                clock_now[0] = clock_now[0] + timedelta(minutes=minutes)
                return {"now": clock_now[0].isoformat()}

            @fixture.post("/__scenario_e__/sweep")
            async def e_sweep():
                count = await shop.sweep(clock_now[0])
                closure = e_state["closure"]
                assert isinstance(closure, dict)
                closure["sweep_count"] = count
                return {"swept": count}

            @fixture.post("/__scenario_e__/observed/admin")
            async def e_observed_admin():
                e_state["observed_admin"] = True
                return {"ok": True}

            @fixture.get("/__scenario_e__/state")
            async def e_read_state():
                return e_state | {"now": clock_now[0].isoformat()}

        if system_scenario == "F":
            f_state: dict[str, object] = {
                "store": str(store),
                "f1": {
                    "id": None,
                    "ref": None,
                    "state": None,
                    "captured": False,
                    "replayed_idempotent": False,
                    "admin_confirmed": False,
                    "delivered": False,
                    "admin_final": False,
                },
                "f2": {
                    "id": None,
                    "ref": None,
                    "attempt_id": None,
                    "payable": None,
                    "state": None,
                    "replayed_idempotent": False,
                    "admin_exception": False,
                    "refunded": False,
                    "admin_settled": False,
                },
                "staff_verified_no_f2_pick": False,
            }

            class ScenarioFOrder(BaseModel):
                order_id: UUID
                attempt_id: UUID | None = None

            @fixture.post("/__scenario_f__/register/{which}")
            async def f_register(which: str, body: ScenarioFOrder):
                if which not in {"f1", "f2"}:
                    raise HTTPException(404)
                async with shop.sessions() as db:
                    order = await db.get(Order, body.order_id)
                    assert order
                    entry = f_state[which]
                    assert isinstance(entry, dict)
                    entry["id"] = str(order.id)
                    entry["ref"] = order.public_ref
                    entry["state"] = order.status
                    if which == "f2":
                        entry["attempt_id"] = str(body.attempt_id) if body.attempt_id else None
                        entry["payable"] = order.payable_paise
                    return entry

            @fixture.post("/__scenario_f__/expire/{which}")
            async def f_expire(which: str):
                if which not in {"f1", "f2"}:
                    raise HTTPException(404)
                entry = f_state[which]
                assert isinstance(entry, dict) and entry["id"]
                async with shop.sessions() as db:
                    order = await db.get(Order, UUID(str(entry["id"])))
                    assert order
                    target = order.reservation_deadline + timedelta(seconds=30)
                    assert target < order.late_payment_until
                    clock_now[0] = target
                swept = await shop.sweep(clock_now[0])
                async with shop.sessions() as db:
                    updated = await db.get(Order, UUID(str(entry["id"])))
                    if updated:
                        entry["state"] = updated.status
                return {"now": clock_now[0].isoformat(), "swept": swept}

            @fixture.post("/__scenario_f__/capture-and-replay/{which}")
            async def f_capture(which: str, attempt_id: UUID | None = None):
                if which not in {"f1", "f2"}:
                    raise HTTPException(404)
                entry = f_state[which]
                assert isinstance(entry, dict) and entry["id"]
                order_id = UUID(str(entry["id"]))
                async with shop.sessions() as db:
                    order = await db.get(Order, order_id)
                    query = select(PaymentAttempt).where(PaymentAttempt.order_id == order_id)
                    if attempt_id is not None:
                        query = query.where(PaymentAttempt.id == attempt_id)
                    else:
                        query = query.order_by(
                            PaymentAttempt.created_at.desc(),
                            PaymentAttempt.id.desc(),
                        )
                    attempt = await db.scalar(query.limit(1))
                    assert order and attempt
                    notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                good(await payment_webhook(shop, notice, payment_secret), 202)
                good(await payment_webhook(shop, notice, payment_secret), 202)
                async with shop.sessions() as db:
                    captures = await db.scalar(
                        select(func.count())
                        .select_from(PaymentCapture)
                        .where(PaymentCapture.order_id == order_id)
                    )
                    refunds = await db.scalar(
                        select(func.count())
                        .select_from(RefundRequest)
                        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
                        .where(PaymentCapture.order_id == order_id)
                    )
                    updated = await db.get(Order, order_id)
                    assert captures == 1
                    assert refunds == (0 if which == "f1" else 1)
                    assert updated
                    entry["state"] = updated.status
                if which == "f1":
                    entry["captured"] = True
                entry["replayed_idempotent"] = True
                return entry

            @fixture.post("/__scenario_f__/exhaust-stock")
            async def f_exhaust_stock():
                async with shop.sessions() as db:
                    lot = await db.get(Lot, shop.scenario.lot)
                    assert lot and lot.sellable_on_hand > lot.reserved
                    qty = lot.sellable_on_hand - lot.reserved
                buyer_order = good(await shop.place(await shop.quote(qty, customer=1), 1), 201)
                return {"order_id": buyer_order["id"], "qty": qty}

            @fixture.post("/__scenario_f__/staff-verified")
            async def f_staff_verified():
                f1 = f_state["f1"]
                assert isinstance(f1, dict) and f1["id"]
                async with shop.sessions() as db:
                    order = await db.get(Order, UUID(str(f1["id"])))
                    if order:
                        f1["state"] = order.status
                        f1["delivered"] = order.status == "DELIVERED"
                f_state["staff_verified_no_f2_pick"] = True
                return {"ok": True}

            @fixture.post("/__scenario_f__/admin-observed/{stage}")
            async def f_admin_observed(stage: str):
                f1 = f_state["f1"]
                f2 = f_state["f2"]
                assert isinstance(f1, dict) and isinstance(f2, dict)
                if stage == "f1_confirmed":
                    f1["admin_confirmed"] = True
                elif stage == "f1_final":
                    f1["admin_final"] = True
                elif stage == "f2_exception":
                    f2["admin_exception"] = True
                elif stage == "f2_settled":
                    f2["admin_settled"] = True
                else:
                    raise HTTPException(404)
                return {"ok": True}

            @fixture.post("/__scenario_f__/process-refunds")
            async def f_process_refunds():
                applied = await process_refunds(
                    ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
                )
                f2 = f_state["f2"]
                assert isinstance(f2, dict) and f2["id"]
                async with shop.sessions() as db:
                    updated = await db.get(Order, UUID(str(f2["id"])))
                    if updated:
                        f2["state"] = updated.status
                f2["refunded"] = True
                return {"applied": applied}

            @fixture.get("/__scenario_f__/state")
            async def f_read_state():
                async with shop.sessions() as db:
                    for which in ("f1", "f2"):
                        entry = f_state[which]
                        assert isinstance(entry, dict)
                        if entry["id"]:
                            order = await db.get(Order, UUID(str(entry["id"])))
                            if order:
                                entry["state"] = order.status
                                if which == "f1" and order.status == "DELIVERED":
                                    entry["delivered"] = True
                return f_state | {"now": clock_now[0].isoformat()}

        if system_scenario == "G":
            assert earlier_lot is not None
            hold_order: dict[str, object] | None = None
            g_state: dict[str, object] = {
                "store": str(store),
                "earlier_lot": str(earlier_lot),
                "main_lot": str(shop.scenario.lot),
                "g1": {
                    "id": None,
                    "ref": None,
                    "payable": None,
                    "state": None,
                    "task_id": None,
                    "report_id": None,
                    "short_reported": False,
                    "admin_resolved": False,
                    "delivered": False,
                    "settled": False,
                },
                "g2": {
                    "id": None,
                    "ref": None,
                    "payable": None,
                    "state": None,
                    "task_id": None,
                    "report_id": None,
                    "short_reported": False,
                    "settled": False,
                    "staff_verified_no_delivery": False,
                },
            }

            class ScenarioGShort(BaseModel):
                task_id: UUID
                report_id: UUID

            @fixture.post("/__scenario_g__/register/{which}")
            async def g_register(which: str, order_id: UUID):
                nonlocal hold_order
                if which not in {"g1", "g2"}:
                    raise HTTPException(404)
                async with shop.sessions() as db:
                    order = await db.get(Order, order_id)
                    attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == order_id)
                        .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                        .limit(1)
                    )
                    assert order and attempt
                    notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                good(await payment_webhook(shop, notice, payment_secret), 202)
                if which == "g1":
                    hold_order = good(await shop.place(await shop.quote(11, customer=1), 1), 201)
                async with shop.sessions() as db:
                    updated = await db.get(Order, order_id)
                    assert updated
                    entry = g_state[which]
                    assert isinstance(entry, dict)
                    entry["id"] = str(updated.id)
                    entry["ref"] = updated.public_ref
                    entry["payable"] = updated.payable_paise
                    entry["state"] = updated.status
                return g_state[which]

            @fixture.post("/__scenario_g__/staff-short/{which}")
            async def g_staff_short(which: str, body: ScenarioGShort):
                if which not in {"g1", "g2"}:
                    raise HTTPException(404)
                entry = g_state[which]
                assert isinstance(entry, dict)
                entry["task_id"] = str(body.task_id)
                entry["report_id"] = str(body.report_id)
                entry["short_reported"] = True
                return entry

            @fixture.post("/__scenario_g__/admin-resolved/g1")
            async def g1_admin_resolved():
                entry = g_state["g1"]
                assert isinstance(entry, dict)
                entry["admin_resolved"] = True
                return {"ok": True}

            @fixture.post("/__scenario_g__/delivered/g1")
            async def g1_delivered():
                entry = g_state["g1"]
                assert isinstance(entry, dict) and entry["id"]
                async with shop.sessions() as db:
                    order = await db.get(Order, UUID(str(entry["id"])))
                    assert order and order.status == "DELIVERED"
                    entry["state"] = order.status
                entry["delivered"] = True
                return {"ok": True}

            @fixture.post("/__scenario_g__/process-refunds")
            async def g_process_refunds():
                applied = await process_refunds(
                    ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
                )
                return {"applied": applied}

            @fixture.post("/__scenario_g__/prepare-g2")
            async def g_prepare_g2():
                nonlocal hold_order
                if hold_order is not None:
                    good(
                        await shop.request(
                            "POST",
                            f"/orders/{hold_order['id']}/cancel",
                            {"expected_revision": hold_order["revision"]},
                            customer=1,
                        )
                    )
                    hold_order = None
                entry = g_state["g1"]
                assert isinstance(entry, dict)
                entry["settled"] = True
                return {"ok": True}

            @fixture.post("/__scenario_g__/settled/g2")
            async def g2_settled():
                entry = g_state["g2"]
                assert isinstance(entry, dict) and entry["id"]
                async with shop.sessions() as db:
                    order = await db.get(Order, UUID(str(entry["id"])))
                    if order:
                        entry["state"] = order.status
                entry["settled"] = True
                return {"ok": True}

            @fixture.post("/__scenario_g__/staff-verified")
            async def g_staff_verified():
                entry = g_state["g2"]
                assert isinstance(entry, dict)
                entry["staff_verified_no_delivery"] = True
                return {"ok": True}

            @fixture.get("/__scenario_g__/state")
            async def g_read_state():
                async with shop.sessions() as db:
                    for which in ("g1", "g2"):
                        entry = g_state[which]
                        assert isinstance(entry, dict)
                        if entry["id"]:
                            order = await db.get(Order, UUID(str(entry["id"])))
                            if order:
                                entry["state"] = order.status
                return g_state

        if system_scenario == "H":
            h_state: dict[str, object] = {
                "store": str(store),
                "main_lot": str(shop.scenario.lot),
                "main_bin": str(shop.scenario.bin_id),
                "h1": {"id": None, "ref": None, "state": None, "task_id": None},
                "h2": {"id": None, "ref": None, "state": None, "task_id": None},
                "staff_ready": False,
                "maintained": False,
                "customer_observed_safety": False,
                "admin_observed_safety": False,
                "staff_unpicked": False,
                "customer_cancelled_h2": False,
                "admin_settled": False,
                "staff_verified": False,
            }

            class ScenarioHReady(BaseModel):
                h1_task: UUID
                h2_task: UUID

            @fixture.post("/__scenario_h__/register/{which}")
            async def h_register(which: str, order_id: UUID):
                if which not in {"h1", "h2"}:
                    raise HTTPException(404)
                async with shop.sessions() as db:
                    order = await db.get(Order, order_id)
                    attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == order_id)
                        .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                        .limit(1)
                    )
                    assert order and attempt
                    notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                good(await payment_webhook(shop, notice, payment_secret), 202)
                async with shop.sessions() as db:
                    updated = await db.get(Order, order_id)
                    assert updated
                    entry = h_state[which]
                    assert isinstance(entry, dict)
                    entry["id"] = str(updated.id)
                    entry["ref"] = updated.public_ref
                    entry["state"] = updated.status
                return h_state[which]

            @fixture.post("/__scenario_h__/staff-ready")
            async def h_staff_ready(body: ScenarioHReady):
                h1 = h_state["h1"]
                h2 = h_state["h2"]
                assert isinstance(h1, dict) and isinstance(h2, dict)
                h1["task_id"] = str(body.h1_task)
                h2["task_id"] = str(body.h2_task)
                h_state["staff_ready"] = True
                return {"ok": True}

            @fixture.post("/__scenario_h__/maintain")
            async def h_maintain():
                swept = await shop.sweep()
                async with shop.sessions() as db:
                    for which in ("h1", "h2"):
                        entry = h_state[which]
                        assert isinstance(entry, dict)
                        if entry["id"]:
                            order = await db.get(Order, UUID(str(entry["id"])))
                            if order:
                                entry["state"] = order.status
                h_state["maintained"] = True
                return {"swept": swept}

            @fixture.post("/__scenario_h__/stage/{name}")
            async def h_stage(name: str):
                valid = {
                    "customer_observed_safety",
                    "admin_observed_safety",
                    "staff_unpicked",
                    "customer_cancelled_h2",
                    "admin_settled",
                    "staff_verified",
                }
                if name not in valid:
                    raise HTTPException(404)
                h_state[name] = True
                return {"ok": True}

            @fixture.post("/__scenario_h__/process-refunds")
            async def h_process_refunds():
                applied = await process_refunds(
                    ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
                )
                return {"applied": applied}

            @fixture.get("/__scenario_h__/state")
            async def h_read_state():
                async with shop.sessions() as db:
                    for which in ("h1", "h2"):
                        entry = h_state[which]
                        assert isinstance(entry, dict)
                        if entry["id"]:
                            order = await db.get(Order, UUID(str(entry["id"])))
                            if order:
                                entry["state"] = order.status
                return h_state

        if system_scenario == "I":
            i_state: dict[str, object] = {
                "store": str(store),
                "other_store": str(shop.scenario.other_store),
                "rider_id": str(enrollments["RIDER"].user_id),
                "main_lot": str(shop.scenario.lot),
                "i1": {
                    "id": None,
                    "ref": None,
                    "payable": None,
                    "state": None,
                    "task_id": None,
                    "receipt_id": None,
                    "case_id": None,
                },
                "i2": {
                    "id": None,
                    "ref": None,
                    "payable": None,
                    "state": None,
                    "task_id": None,
                    "receipt_id": None,
                    "before_sellable": None,
                    "before_blocked": None,
                },
                "i1_dispatched": False,
                "customer_i1_out": False,
                "i1_failed_1": False,
                "customer_i1_failed_1": False,
                "i1_reattempted": False,
                "i1_returned": False,
                "i1_keep_blocked": False,
                "i1_case_opened": False,
                "i1_closed": False,
                "i2_returned": False,
                "i2_closed": False,
                "staff_verified": False,
            }

            class ScenarioIStage(BaseModel):
                task_id: str | None = None
                receipt_id: str | None = None
                case_id: str | None = None

            @fixture.post("/__scenario_i__/register/{which}")
            async def i_register(
                which: str, order_id: UUID | None = None, reference: str | None = None
            ):
                if which not in {"i1", "i2"}:
                    raise HTTPException(404)
                if which == "i1":
                    assert order_id is not None
                    async with shop.sessions() as db:
                        order = await db.get(Order, order_id)
                        attempt = await db.scalar(
                            select(PaymentAttempt)
                            .where(PaymentAttempt.order_id == order_id)
                            .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                            .limit(1)
                        )
                        assert order and attempt
                        notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                    good(await payment_webhook(shop, notice, payment_secret), 202)
                    async with shop.sessions() as db:
                        updated = await db.get(Order, order_id)
                        assert updated
                        entry = i_state["i1"]
                        assert isinstance(entry, dict)
                        entry["id"] = str(updated.id)
                        entry["ref"] = updated.public_ref
                        entry["payable"] = updated.payable_paise
                        entry["state"] = updated.status
                    return i_state["i1"]
                assert reference is not None
                async with shop.sessions() as db:
                    updated = await db.scalar(select(Order).where(Order.public_ref == reference))
                    assert updated
                    entry = i_state["i2"]
                    assert isinstance(entry, dict)
                    entry["id"] = str(updated.id)
                    entry["ref"] = updated.public_ref
                    entry["payable"] = updated.payable_paise
                    entry["state"] = updated.status
                return i_state["i2"]

            @fixture.post("/__scenario_i__/stage/{name}")
            async def i_stage(name: str, body: ScenarioIStage | None = None):
                valid = {
                    "i1_dispatched",
                    "customer_i1_out",
                    "i1_failed_1",
                    "customer_i1_failed_1",
                    "i1_reattempted",
                    "i1_returned",
                    "i1_keep_blocked",
                    "i1_case_opened",
                    "i1_closed",
                    "i2_returned",
                    "i2_closed",
                    "staff_verified",
                }
                if name not in valid:
                    raise HTTPException(404)
                if body is not None:
                    if name in {"i1_failed_1", "i1_returned", "i1_case_opened"}:
                        bucket = i_state["i1"]
                    elif name == "i2_returned":
                        bucket = i_state["i2"]
                    else:
                        bucket = None
                    if isinstance(bucket, dict):
                        if body.task_id:
                            bucket["task_id"] = body.task_id
                        if body.receipt_id:
                            bucket["receipt_id"] = body.receipt_id
                        if body.case_id:
                            bucket["case_id"] = body.case_id
                if name == "i2_returned":
                    async with shop.sessions() as db:
                        lot = await db.get(Lot, shop.scenario.lot)
                        assert lot
                        bucket = i_state["i2"]
                        assert isinstance(bucket, dict)
                        bucket["before_sellable"] = lot.sellable_on_hand
                        bucket["before_blocked"] = lot.blocked_on_hand
                i_state[name] = True
                return {"ok": True}

            @fixture.post("/__scenario_i__/verify-i2-restock")
            async def i_verify_i2_restock():
                entry = i_state["i2"]
                assert isinstance(entry, dict)
                before_sellable = entry["before_sellable"]
                before_blocked = entry["before_blocked"]
                assert isinstance(before_sellable, int) and isinstance(before_blocked, int)
                async with shop.sessions() as db:
                    lot = await db.get(Lot, shop.scenario.lot)
                    assert lot
                    assert lot.sellable_on_hand == before_sellable + 1
                    assert lot.blocked_on_hand == before_blocked - 1
                    return {
                        "sellable_on_hand": lot.sellable_on_hand,
                        "blocked_on_hand": lot.blocked_on_hand,
                    }

            @fixture.post("/__scenario_i__/process-refunds")
            async def i_process_refunds():
                applied = await process_refunds(
                    ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
                )
                return {"applied": applied}

            @fixture.get("/__scenario_i__/state")
            async def i_read_state():
                async with shop.sessions() as db:
                    for which in ("i1", "i2"):
                        entry = i_state[which]
                        assert isinstance(entry, dict)
                        if entry["id"]:
                            order = await db.get(Order, UUID(str(entry["id"])))
                            if order:
                                entry["state"] = order.status
                return i_state

        if system_scenario == "K":
            k_state: dict[str, object] = {
                "store": str(store),
                "lot": str(shop.scenario.lot),
                "bin": str(shop.scenario.bin_id),
                "draft_id": None,
                "evidence_id": None,
                "count_id": None,
                "line_id": None,
                "staff_synced": False,
                "admin_reviewed": False,
                "adjustment_id": None,
                "adjustment_requested": False,
                "admin_approved": False,
            }

            class ScenarioKSync(BaseModel):
                draft_id: UUID
                evidence_id: UUID
                count_id: UUID
                line_id: UUID

            class ScenarioKAdj(BaseModel):
                adjustment_id: UUID

            @fixture.post("/__scenario_k__/staff-synced")
            async def k_staff_synced(body: ScenarioKSync):
                async with shop.sessions() as db:
                    uploaded = await db.scalar(
                        select(func.count())
                        .select_from(EvidenceObject)
                        .where(EvidenceObject.uploaded_by == enrollments["RECEIVER"].user_id)
                    )
                    assert uploaded == 1, f"Expected single idempotent upload, got {uploaded}"
                k_state["draft_id"] = str(body.draft_id)
                k_state["evidence_id"] = str(body.evidence_id)
                k_state["count_id"] = str(body.count_id)
                k_state["line_id"] = str(body.line_id)
                k_state["staff_synced"] = True
                return {"uploaded": uploaded}

            @fixture.post("/__scenario_k__/admin-reviewed")
            async def k_admin_reviewed():
                k_state["admin_reviewed"] = True
                return {"ok": True}

            @fixture.post("/__scenario_k__/adjustment-requested")
            async def k_adjustment_requested(body: ScenarioKAdj):
                k_state["adjustment_id"] = str(body.adjustment_id)
                k_state["adjustment_requested"] = True
                return {"ok": True}

            @fixture.post("/__scenario_k__/admin-approved")
            async def k_admin_approved():
                k_state["admin_approved"] = True
                return {"ok": True}

            @fixture.get("/__scenario_k__/state")
            async def k_read_state():
                return k_state

        if system_scenario == "L":
            async with shop.sessions() as db:
                super2 = await provision_staff(
                    db,
                    login_name="super2.system-web",
                    employee_code="SYSTEM-SUPER-2",
                    display_name="Second Super Admin",
                    role=RoleCode.SUPER_ADMIN,
                    password=PASSWORD,
                    request_id=uuid4(),
                )
                await db.commit()
            assert browser_super is not None
            assert browser_manager is not None
            l_state: dict[str, object] = {
                "store": str(store),
                "other_store": str(shop.scenario.other_store),
                "order_id": None,
                "order_ref": None,
                "evidence_id": None,
                "order_ready": False,
                "invoice_ready": False,
                "customer_cross_done": False,
                "staff_cross_done": False,
                "admin_revoked_all": False,
                "customer_revocation_verified": False,
                "staff_revocation_verified": False,
            }

            class ScenarioLOrderReady(BaseModel):
                evidence_id: UUID

            @fixture.post("/__scenario_l__/register-order")
            async def l_register_order(order_id: UUID):
                async with shop.sessions() as db:
                    order = await db.get(Order, order_id)
                    attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == order_id)
                        .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                        .limit(1)
                    )
                    assert order and attempt
                    notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                good(await payment_webhook(shop, notice, payment_secret), 202)
                async with shop.sessions() as db:
                    updated = await db.get(Order, order_id)
                    assert updated and updated.status == "CONFIRMED"
                    l_state["order_id"] = str(updated.id)
                    l_state["order_ref"] = updated.public_ref
                return {"id": l_state["order_id"]}

            @fixture.post("/__scenario_l__/order-ready")
            async def l_order_ready(body: ScenarioLOrderReady):
                l_state["evidence_id"] = str(body.evidence_id)
                l_state["order_ready"] = True
                return {"ok": True}

            @fixture.post("/__scenario_l__/stage/{name}")
            async def l_stage(name: str):
                nonlocal admin_done
                valid = {
                    "invoice_ready",
                    "customer_cross_done",
                    "staff_cross_done",
                    "admin_revoked_all",
                    "customer_revocation_verified",
                    "staff_revocation_verified",
                    "admin_done",
                }
                if name not in valid:
                    raise HTTPException(404)
                if name == "admin_done":
                    admin_done = True
                    if staff_done and customer_done:
                        done.set()
                else:
                    l_state[name] = True
                return {"ok": True}

            @fixture.get("/__scenario_l__/context")
            async def l_context():
                roles: dict[str, dict[str, str]] = {}
                async with shop.sessions() as db:
                    for code, member in enrollments.items():
                        assignment_id = await db.scalar(
                            select(UserRole.id)
                            .where(
                                UserRole.user_id == member.user_id,
                                UserRole.role_code == RoleCode(code),
                                UserRole.revoked_at.is_(None),
                            )
                            .limit(1)
                        )
                        roles[code] = {
                            "user_id": str(member.user_id),
                            "assignment_id": str(assignment_id) if assignment_id else "",
                        }
                    mgr_assignment = await db.scalar(
                        select(UserRole.id)
                        .where(
                            UserRole.user_id == browser_manager.user_id,
                            UserRole.role_code == RoleCode.MANAGER,
                            UserRole.revoked_at.is_(None),
                        )
                        .limit(1)
                    )
                    roles["ADMIN_MANAGER"] = {
                        "user_id": str(browser_manager.user_id),
                        "assignment_id": str(mgr_assignment) if mgr_assignment else "",
                    }
                return {
                    **l_state,
                    "super1_id": str(browser_super.user_id),
                    "super2_id": str(super2.user_id),
                    "super2_code": parse_uri(super2.authenticator_uri).now(),
                    "roles": roles,
                }

            @fixture.post("/__scenario_l__/revoke-customer")
            async def l_revoke_customer():
                async with shop.sessions() as db:
                    user_id = await db.scalar(
                        select(CustomerProfile.user_id).where(
                            CustomerProfile.phone_e164 == "+919810000001"
                        )
                    )
                    assert user_id
                    user = await db.get(User, user_id, with_for_update=True)
                    assert user
                    user.status = "DISABLED"
                    sessions = list(
                        await db.scalars(
                            select(AuthSession).where(
                                AuthSession.user_id == user_id, AuthSession.revoked_at.is_(None)
                            )
                        )
                    )
                    now = datetime.now(UTC)
                    for row in sessions:
                        row.revoked_at = now
                    await db.commit()
                    return {"user_id": str(user_id), "revoked": len(sessions)}

            @fixture.get("/__scenario_l__/state")
            async def l_read_state():
                return l_state

        if system_scenario == "M":
            assert m_expired_lot is not None
            async with shop.sessions() as db:
                lot_row = await db.get(Lot, m_expired_lot, with_for_update=True)
                assert lot_row is not None
                lot_row.expires_on = date.today() - timedelta(days=1)
                for event_name in (
                    "ORDER_CONFIRMED",
                    "ORDER_DISPATCHED",
                    "ORDER_CANCELLED",
                    "INVOICE_AVAILABLE",
                    "PAYMENT_PAID",
                    "REFUND_INITIATED",
                    "REFUND_SETTLED",
                    "SUPPORT_CASE_UPDATED",
                    "ADMIN_M_DEAD_LETTER",
                ):
                    db.add(
                        NotificationTemplate(
                            event_type=event_name,
                            channel="SMS",
                            revision=1,
                            approved_by=browser_super.user_id,
                            template_ref=f"m_{event_name.lower()}",
                        )
                    )
                await db.commit()

            m_state: dict[str, object] = {
                "store": str(store),
                "main_lot": str(shop.scenario.lot),
                "expired_lot": str(m_expired_lot),
                "expire_order_id": None,
                "delivered_order_id": None,
                "delivered_ref": None,
                "hosted_order_id": None,
                "hosted_ref": None,
                "dead_event_id": None,
                "delivered_outbox_id": None,
                "support_case_id": None,
                "invoice_id": None,
                "orders_seeded": False,
                "staff_placed_hosted": False,
                "staff_delivered": False,
                "admin_invoiced": False,
                "admin_refund_requested": False,
                "worker_cycle_done": False,
                "grace_cancelled_done": False,
                "dead_letter_replayed": False,
                "worker_replay_done": False,
            }
            m_watch_task: asyncio.Task[None] | None = None

            class ScenarioMOrders(BaseModel):
                expire_id: UUID
                delivered_id: UUID

            class ScenarioMHosted(BaseModel):
                reference: str

            class ScenarioMInvoice(BaseModel):
                invoice_id: UUID

            class ScenarioMCase(BaseModel):
                case_id: UUID

            async def _watch_m_worker() -> None:
                store_uuid = store
                for _ in range(75):
                    await asyncio.sleep(2)
                    if not (
                        m_state["orders_seeded"]
                        and m_state["hosted_order_id"]
                        and m_state["delivered_outbox_id"]
                        and m_state["dead_event_id"]
                    ):
                        continue
                    async with shop.sessions() as db:
                        exp_order = await db.get(Order, UUID(str(m_state["expire_order_id"])))
                        lot_after = await db.get(Lot, m_expired_lot)
                        hosted_msg = await db.get(
                            assisted_service.AssistedPaymentMessage,
                            UUID(str(m_state["hosted_order_id"])),
                        )
                        refund_row = await db.scalar(
                            select(RefundRequest)
                            .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
                            .where(
                                PaymentCapture.order_id == UUID(str(m_state["delivered_order_id"]))
                            )
                            .limit(1)
                        )
                        rec_row = await db.scalar(
                            select(PaymentReconciliation)
                            .join(
                                PaymentAttempt,
                                PaymentAttempt.id == PaymentReconciliation.payment_attempt_id,
                            )
                            .where(
                                PaymentAttempt.order_id == UUID(str(m_state["delivered_order_id"]))
                            )
                            .limit(1)
                        )
                        deliv_outbox = await db.get(
                            OutboxEvent, UUID(str(m_state["delivered_outbox_id"]))
                        )
                        dead_outbox = await db.get(OutboxEvent, UUID(str(m_state["dead_event_id"])))
                        beat_done = (
                            exp_order is not None
                            and exp_order.status == "CANCELLED"
                            and lot_after is not None
                            and lot_after.status == "EXPIRED"
                            and lot_after.blocked_on_hand == 2
                            and lot_after.sellable_on_hand == 0
                            and hosted_msg is not None
                            and hosted_msg.state == "SENT"
                            and refund_row is not None
                            and refund_row.state == "SETTLED"
                            and rec_row is not None
                            and deliv_outbox is not None
                            and deliv_outbox.state == "DONE"
                            and dead_outbox is not None
                            and dead_outbox.state == "DEAD"
                        )
                    if beat_done:
                        break
                else:
                    raise AssertionError(
                        "Timed out waiting for Beat + Celery worker on Scenario M jobs"
                    )

                await asyncio.to_thread(
                    lambda: celery_app.send_task("inventory.reconcile").get(timeout=30)
                )
                async with shop.sessions() as db:
                    run_row = await db.scalar(
                        select(ReconciliationRun)
                        .where(ReconciliationRun.store_id == store_uuid)
                        .order_by(ReconciliationRun.created_at.desc())
                        .limit(1)
                    )
                    assert run_row is not None and run_row.issue_count == 0
                m_state["grace_cancelled_done"] = True
                m_state["worker_cycle_done"] = True

            @fixture.post("/__scenario_m__/register-orders")
            async def m_register_orders(body: ScenarioMOrders):
                now = datetime.now(UTC)
                async with shop.sessions() as db:
                    expire_order = await db.get(Order, body.expire_id)
                    assert expire_order and expire_order.status == "PENDING_PAYMENT"

                    delivered_order = await db.get(Order, body.delivered_id)
                    attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == body.delivered_id)
                        .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                        .limit(1)
                    )
                    assert delivered_order and attempt
                    notice = capture_notice({"id": str(attempt.id)}, delivered_order.payable_paise)

                good(await payment_webhook(shop, notice, payment_secret), 202)
                async with shop.sessions() as db:
                    confirmed = await db.get(Order, body.delivered_id)
                    assert confirmed and confirmed.status == "CONFIRMED"
                    delivered_outbox = await db.scalar(
                        select(OutboxEvent).where(
                            OutboxEvent.aggregate_id == body.delivered_id,
                            OutboxEvent.event_type == "ORDER_CONFIRMED",
                        )
                    )
                    assert delivered_outbox is not None
                    other_pending = list(
                        await db.scalars(select(OutboxEvent).where(OutboxEvent.state == "PENDING"))
                    )
                    for row in other_pending:
                        row.next_at = now + timedelta(minutes=2)
                    dead_event = OutboxEvent(
                        id=uuid4(),
                        aggregate_type="order",
                        aggregate_id=body.delivered_id,
                        version=99,
                        event_type="ADMIN_M_DEAD_LETTER",
                        store_id=store,
                        customer_id=confirmed.customer_id,
                        payload={"public_ref": confirmed.public_ref},
                        next_at=now - timedelta(seconds=15),
                    )
                    db.add(dead_event)
                    await db.commit()
                    dead_id = dead_event.id
                    deliv_outbox_id = delivered_outbox.id
                    m_state["delivered_ref"] = confirmed.public_ref

                for _ in range(4):
                    assert (
                        await send_notifications(
                            ScopedSessions(shop.sessions), FailingSmsProvider(), limit=1
                        )
                        == 0
                    )
                    async with shop.sessions() as db:
                        dead_row = await db.get(OutboxEvent, dead_id, with_for_update=True)
                        assert dead_row is not None
                        dead_row.next_at = now - timedelta(seconds=10)
                        await db.commit()

                async with shop.sessions() as db:
                    dead_row = await db.get(OutboxEvent, dead_id, with_for_update=True)
                    assert dead_row is not None
                    dead_row.attempts = settings.notification_max_attempts
                    dead_row.next_at = now - timedelta(seconds=10)
                    for row in await db.scalars(
                        select(OutboxEvent).where(
                            OutboxEvent.id != dead_id, OutboxEvent.state == "PENDING"
                        )
                    ):
                        row.next_at = now - timedelta(seconds=5)
                    await db.commit()

                m_state["expire_order_id"] = str(body.expire_id)
                m_state["delivered_order_id"] = str(body.delivered_id)
                m_state["dead_event_id"] = str(dead_id)
                m_state["delivered_outbox_id"] = str(deliv_outbox_id)
                m_state["orders_seeded"] = True
                return m_state

            @fixture.post("/__scenario_m__/register-hosted")
            async def m_register_hosted(body: ScenarioMHosted):
                async with shop.sessions() as db:
                    hosted_order = await db.scalar(
                        select(Order).where(Order.public_ref == body.reference)
                    )
                    assert hosted_order is not None
                    m_state["hosted_order_id"] = str(hosted_order.id)
                m_state["hosted_ref"] = body.reference
                m_state["staff_placed_hosted"] = True
                return {"ok": True}

            @fixture.post("/__scenario_m__/invoiced")
            async def m_invoiced(body: ScenarioMInvoice):
                m_state["invoice_id"] = str(body.invoice_id)
                m_state["admin_invoiced"] = True
                return {"ok": True}

            @fixture.post("/__scenario_m__/support-case")
            async def m_support_case(body: ScenarioMCase):
                m_state["support_case_id"] = str(body.case_id)
                return {"ok": True}

            @fixture.post("/__scenario_m__/deliver-replay")
            async def m_deliver_replay():
                m_state["dead_letter_replayed"] = True
                await asyncio.to_thread(
                    lambda: celery_app.send_task("notifications.deliver").get(timeout=30)
                )
                async with shop.sessions() as db:
                    dead_row = await db.get(OutboxEvent, UUID(str(m_state["dead_event_id"])))
                    record = await db.scalar(
                        select(NotificationRecord).where(
                            NotificationRecord.event_id == UUID(str(m_state["dead_event_id"])),
                            NotificationRecord.channel == "SMS",
                        )
                    )
                    latest_attempt = await db.scalar(
                        select(NotificationAttempt)
                        .where(NotificationAttempt.notification_id == record.id)
                        .order_by(NotificationAttempt.number.desc())
                        .limit(1)
                    )
                    assert dead_row is not None and dead_row.state == "DONE"
                    assert record is not None and record.state == "SUBMITTED"
                    assert latest_attempt is not None and latest_attempt.outcome == "SUBMITTED"
                m_state["worker_replay_done"] = True
                return {"ok": True}

            @fixture.post("/__scenario_m__/stage/{name}")
            async def m_stage(name: str):
                nonlocal admin_done, m_watch_task
                valid = {"staff_delivered", "admin_refund_requested", "admin_done"}
                if name not in valid:
                    raise HTTPException(404)
                if name == "admin_done":
                    admin_done = True
                    if staff_done and customer_done:
                        done.set()
                else:
                    m_state[name] = True
                    if name == "admin_refund_requested" and m_watch_task is None:
                        m_watch_task = asyncio.create_task(_watch_m_worker())
                return {"ok": True}

            @fixture.get("/__scenario_m__/state")
            async def m_read_state():
                return m_state

        if system_scenario == "N":
            async with shop.sessions() as db:
                assert browser_super is not None
                for event_name in (
                    "ORDER_CONFIRMED",
                    "ORDER_DISPATCHED",
                    "INVOICE_AVAILABLE",
                    "PAYMENT_PAID",
                    "SUPPORT_CASE_UPDATED",
                    "REFUND_INITIATED",
                    "REFUND_SETTLED",
                    "N_OUTAGE_EVENT",
                ):
                    db.add(
                        NotificationTemplate(
                            event_type=event_name,
                            channel="SMS",
                            revision=1,
                            approved_by=browser_super.user_id,
                            template_ref=f"n_{event_name.lower()}",
                        )
                    )
                await db.commit()

            n_state: dict[str, object] = {
                "store": str(store),
                "lot": str(shop.scenario.lot),
                "bin": str(shop.scenario.bin_id),
                "supplier": str(shop.scenario.supplier),
                "version": str(shop.scenario.version),
                "n1_order_id": None,
                "n1_order_ref": None,
                "support_case_id": None,
                "dead_event_id": None,
                "upi_order_id": None,
                "s3_baseline_count": None,
                "s3_ready_for_outage": False,
                "s3_stopped": False,
                "s3_outage_verified": False,
                "s3_started_empty": False,
                "s3_missing_bucket_verified": False,
                "s3_bucket_restored": False,
                "s3_recovered": False,
                "admin_invoiced": False,
                "refund_fault_verified": False,
                "sms_dead_ready": False,
                "customer_n_done": False,
                "staff_n_done": False,
                "redis_outage_verified": False,
                "customer_redis_done": False,
                "admin_done": False,
            }

            class ScenarioNOrder(BaseModel):
                order_id: UUID

            class ScenarioNClean(BaseModel):
                baseline_count: int

            class ScenarioNCase(BaseModel):
                case_id: UUID

            class ScenarioNRef(BaseModel):
                reference: str

            @fixture.get("/__scenario_n__/evidence-count")
            async def n_evidence_count():
                async with shop.sessions() as db:
                    count = await db.scalar(select(func.count()).select_from(EvidenceObject))
                    return {"count": int(count or 0)}

            @fixture.post("/__scenario_n__/s3-baseline")
            async def n_s3_baseline(body: ScenarioNClean):
                n_state["s3_baseline_count"] = body.baseline_count
                n_state["s3_ready_for_outage"] = True
                return {"ok": True}

            @fixture.post("/__scenario_n__/ensure-bucket")
            async def n_ensure_bucket():
                from botocore.exceptions import ClientError

                bucket = settings.s3_bucket
                with closing(evidence._storage_client()) as storage:
                    try:
                        storage.head_bucket(Bucket=bucket)
                    except ClientError as error:
                        if error.response["ResponseMetadata"]["HTTPStatusCode"] != 404:
                            raise
                        storage.create_bucket(Bucket=bucket)
                    storage.head_bucket(Bucket=bucket)
                return {"ok": True, "bucket": bucket}

            @fixture.post("/__scenario_n__/n1-webhooks")
            async def n_webhooks(body: ScenarioNOrder):
                async with shop.sessions() as db:
                    order = await db.get(Order, body.order_id)
                    attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == body.order_id)
                        .order_by(PaymentAttempt.created_at.desc(), PaymentAttempt.id.desc())
                        .limit(1)
                    )
                    assert order is not None and attempt is not None
                    notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
                bad_sig_res = await payment_webhook(shop, notice, "invalid-wrong-hmac-secret-1234")
                assert bad_sig_res.status_code == 401
                for _ in range(3):
                    good(await payment_webhook(shop, notice, payment_secret), 202)
                async with shop.sessions() as db:
                    confirmed = await db.get(Order, body.order_id)
                    captures = await db.scalar(
                        select(func.count())
                        .select_from(PaymentCapture)
                        .where(PaymentCapture.order_id == body.order_id)
                    )
                    outboxes = await db.scalar(
                        select(func.count())
                        .select_from(OutboxEvent)
                        .where(
                            OutboxEvent.aggregate_id == body.order_id,
                            OutboxEvent.event_type == "ORDER_CONFIRMED",
                        )
                    )
                    assert confirmed is not None and confirmed.status == "CONFIRMED"
                    assert captures == 1
                    assert outboxes == 1
                    n_state["n1_order_id"] = str(confirmed.id)
                    n_state["n1_order_ref"] = confirmed.public_ref
                return {"captures": 1}

            @fixture.post("/__scenario_n__/support-case")
            async def n_support_case(body: ScenarioNCase):
                n_state["support_case_id"] = str(body.case_id)
                return {"ok": True}

            @fixture.post("/__scenario_n__/n5-fault-refund")
            async def n_fault_refund():
                order_id = UUID(str(n_state["n1_order_id"]))

                class TimeoutProvider(LocalHostedProvider):
                    async def create_refund(self, payment_id: str, amount: int, request_id: UUID):
                        raise CommandProblem(503, "PAYMENT_GATEWAY_TIMEOUT")

                    async def lookup_captures(self, attempt_id: UUID, link_id: str):
                        raise CommandProblem(503, "PAYMENT_GATEWAY_TIMEOUT")

                faulty = TimeoutProvider(payment_secret)
                sessions = ScopedSessions(shop.sessions)
                assert await payments_refunds.process_refunds(sessions, faulty) == 0
                await payments_reconciliation.reconcile_payments(sessions, faulty)

                async with shop.sessions() as db:
                    refund = await db.scalar(
                        select(RefundRequest)
                        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
                        .where(PaymentCapture.order_id == order_id)
                        .limit(1)
                    )
                    assert refund is not None and refund.state == "PROCESSING"
                    r_attempt = await db.get(RefundAttempt, refund.id, with_for_update=True)
                    assert r_attempt is not None
                    assert r_attempt.tries == 1
                    assert r_attempt.last_error == "PAYMENT_GATEWAY_TIMEOUT"
                    rec = await db.scalar(
                        select(PaymentReconciliation)
                        .join(
                            PaymentAttempt,
                            PaymentAttempt.id == PaymentReconciliation.payment_attempt_id,
                        )
                        .where(PaymentAttempt.order_id == order_id)
                        .order_by(PaymentReconciliation.checked_at.desc())
                        .limit(1)
                    )
                    assert rec is not None and rec.outcome == "PAYMENT_GATEWAY_TIMEOUT"
                    r_attempt.last_tried_at = (
                        datetime.now(UTC) - payments_refunds.RETRY_INTERVAL - timedelta(seconds=5)
                    )
                    p_attempt = await db.scalar(
                        select(PaymentAttempt)
                        .where(PaymentAttempt.order_id == order_id)
                        .with_for_update()
                        .limit(1)
                    )
                    assert p_attempt is not None
                    p_attempt.checked_at = (
                        datetime.now(UTC)
                        - payments_reconciliation.CHECK_INTERVAL
                        - timedelta(seconds=5)
                    )
                    await db.commit()

                healthy = LocalHostedProvider(payment_secret)
                assert await payments_refunds.process_refunds(sessions, healthy) == 1
                await payments_reconciliation.reconcile_payments(sessions, healthy)
                async with shop.sessions() as db:
                    settled = await db.scalar(
                        select(RefundRequest)
                        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
                        .where(PaymentCapture.order_id == order_id)
                        .limit(1)
                    )
                    assert settled is not None and settled.state == "SETTLED"
                    rec_after = await db.scalar(
                        select(PaymentReconciliation)
                        .join(
                            PaymentAttempt,
                            PaymentAttempt.id == PaymentReconciliation.payment_attempt_id,
                        )
                        .where(PaymentAttempt.order_id == order_id)
                        .order_by(PaymentReconciliation.checked_at.desc())
                        .limit(1)
                    )
                    assert rec_after is not None and rec_after.outcome == "CHECKED"
                n_state["refund_fault_verified"] = True
                return {"settled": True}

            @fixture.post("/__scenario_n__/seed-sms-dead")
            async def n_seed_sms_dead():
                order_id = UUID(str(n_state["n1_order_id"]))
                now = datetime.now(UTC)
                async with shop.sessions() as db:
                    order = await db.get(Order, order_id)
                    assert order is not None
                    for row in await db.scalars(
                        select(OutboxEvent).where(OutboxEvent.state == "PENDING")
                    ):
                        row.next_at = now + timedelta(minutes=2)
                    dead_event = OutboxEvent(
                        id=uuid4(),
                        aggregate_type="order",
                        aggregate_id=order_id,
                        version=77,
                        event_type="N_OUTAGE_EVENT",
                        store_id=store,
                        customer_id=order.customer_id,
                        payload={"public_ref": order.public_ref},
                        next_at=now - timedelta(seconds=15),
                    )
                    db.add(dead_event)
                    await db.commit()
                    dead_id = dead_event.id
                sessions = ScopedSessions(shop.sessions)
                for _ in range(settings.notification_max_attempts):
                    assert await send_notifications(sessions, FailingSmsProvider(), limit=1) == 0
                    async with shop.sessions() as db:
                        dead_row = await db.get(OutboxEvent, dead_id, with_for_update=True)
                        assert dead_row is not None
                        if dead_row.state == "PENDING":
                            dead_row.next_at = now - timedelta(seconds=10)
                            await db.commit()
                async with shop.sessions() as db:
                    dead_row = await db.get(OutboxEvent, dead_id)
                    assert dead_row is not None and dead_row.state == "DEAD"
                    for row in await db.scalars(
                        select(OutboxEvent).where(OutboxEvent.state == "PENDING")
                    ):
                        row.next_at = now - timedelta(seconds=5)
                    await db.commit()
                n_state["dead_event_id"] = str(dead_id)
                n_state["sms_dead_ready"] = True
                return {"dead_event_id": str(dead_id)}

            @fixture.post("/__scenario_n__/deliver-sms-replay")
            async def n_deliver_sms_replay():
                dead_id = UUID(str(n_state["dead_event_id"]))
                now = datetime.now(UTC)
                async with shop.sessions() as db:
                    for row in await db.scalars(
                        select(OutboxEvent).where(
                            OutboxEvent.id != dead_id, OutboxEvent.state == "PENDING"
                        )
                    ):
                        row.next_at = now + timedelta(minutes=1)
                    await db.commit()
                assert (
                    await send_notifications(
                        ScopedSessions(shop.sessions), LocalSmsProvider(), limit=1
                    )
                    == 1
                )
                async with shop.sessions() as db:
                    dead_row = await db.get(OutboxEvent, dead_id)
                    record = await db.scalar(
                        select(NotificationRecord).where(
                            NotificationRecord.event_id == dead_id,
                            NotificationRecord.channel == "SMS",
                        )
                    )
                    assert dead_row is not None and dead_row.state == "DONE"
                    assert record is not None and record.state == "SUBMITTED"
                return {"ok": True}

            @fixture.post("/__scenario_n__/register-upi")
            async def n_register_upi(body: ScenarioNRef):
                async with shop.sessions() as db:
                    row = await db.scalar(select(Order).where(Order.public_ref == body.reference))
                    assert row is not None
                    n_state["upi_order_id"] = str(row.id)
                    return {"order_id": str(row.id)}

            @fixture.post("/__scenario_n__/upi-fault/{mode}")
            async def n_upi_fault(mode: str):
                if mode == "timeout":
                    local_upi.fail_lookup = "UPI_GATEWAY_TIMEOUT"
                elif mode == "clear":
                    local_upi.fail_lookup = None
                else:
                    raise HTTPException(404)
                return {"ok": True}

            @fixture.post("/__scenario_n__/upi-captured/{qr_id}")
            async def n_upi_captured(qr_id: str):
                if qr_id not in local_upi.amounts:
                    raise HTTPException(404)
                local_upi.fail_lookup = None
                local_upi.captured.add(qr_id)
                return {"captured": qr_id}

            @fixture.post("/__scenario_n__/stage/{name}")
            async def n_stage(name: str):
                nonlocal admin_done
                if name == "admin_done":
                    admin_done = True
                    n_state["admin_done"] = True
                    if staff_done and customer_done:
                        done.set()
                    return {"ok": True}
                if name not in n_state or not isinstance(n_state[name], bool):
                    raise HTTPException(404)
                n_state[name] = True
                return {"ok": True}

            @fixture.get("/__scenario_n__/state")
            async def n_read_state():
                return n_state

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        await asyncio.wait_for(done.wait(), timeout=600 if native else 360 if system else 240)
    finally:
        server.should_exit = True
        await task

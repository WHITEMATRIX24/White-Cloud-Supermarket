from asyncio import CancelledError, gather
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from hashlib import sha256
from hmac import digest
from json import dumps
from uuid import UUID, uuid4

import pytest
from conftest import historical_schema
from pydantic import SecretStr
from redis.asyncio import Redis
from sqlalchemy import func, select, text, update
from sqlalchemy.engine import Connection
from sqlalchemy.exc import DBAPIError
from test_publication import Scenario, Sessions, assert_problem, prepare_product
from test_publication import scenario as publication_scenario

from alembic import command
from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders import router as assisted_router
from app.modules.assisted_orders.maintenance import deliver_payment_links
from app.modules.assisted_orders.models import (
    AssistedOrderSession,
    AssistedPaymentMessage,
    DoorCollection,
)
from app.modules.audit.models import AuditEvent
from app.modules.catalogue.models import ProductLabelVersion, ProductVersion
from app.modules.delivery_capacity.models import CapacityAllocation, CapacityWindow
from app.modules.delivery_capacity.service import CapacityInput, create_policy
from app.modules.delivery_pricing.service import FeeInput, create_rule
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import ActorContext, RoleCode
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.models import User
from app.modules.identity.sessions import start_session
from app.modules.inventory.custody import bin_transfer, lock_custody, record_movement
from app.modules.inventory.expiry import process_expiry
from app.modules.inventory.integrity_models import LotBinBalance
from app.modules.inventory.models import Bin, Lot, StockMovement, StoreInventory
from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission, post_receipt
from app.modules.inventory.reconciliation import reconcile
from app.modules.inventory.reservation_models import Reservation, ReservationAllocation
from app.modules.orders import checkout as checkout_service
from app.modules.orders import quotes as quote_service
from app.modules.orders.lifecycle import maintain_order
from app.modules.orders.models import Order, OrderException, OrderItem
from app.modules.payments.models import (
    PaymentCapture,
    PaymentEvent,
    PaymentReconciliation,
    RefundAttempt,
    RefundItemAllocation,
    RefundRequest,
)
from app.modules.payments.providers import LocalHostedProvider, ProviderNotice
from app.modules.payments.reconciliation import reconcile_payments
from app.modules.payments.refunds import process_refunds
from app.modules.payments.service import record_notice
from app.modules.platform.models import ServiceArea, ServiceAreaPostalCode, StoreServiceArea
from app.modules.platform.operating import (
    EffectiveConfig,
    ScheduleInput,
    create_closure,
    create_schedule,
)
from app.modules.taxation.commerce import (
    ProductTaxInput,
    StoreTaxInput,
    compute_tax,
    create_product_profile,
    create_store_context,
)
from app.modules.taxation.delivery import TaxProfileInput, create_profile
from app.worker.commerce_tasks import sweep_orders

scenario = publication_scenario


def good(response, status=200):
    assert response.status_code == status, response.text
    return response.json()


def address_fields(**changes):
    return {
        "label": "Home",
        "recipient_name": "Checkout Fixture",
        "contact_phone": "9810000001",
        "building": "Number 27",
        "street": "Market Road",
        "locality": "North",
        "city": "Bengaluru",
        "state": "Karnataka",
        "postal_code": "560001",
        **changes,
    }


def period(at: datetime, **changes):
    return {
        "starts_at": at - timedelta(hours=1),
        "ends_at": at + timedelta(days=9),
        "expected_revision": 0,
        "reason": "Reviewed isolated test inputs",
        **changes,
    }


class ScopedSessions:
    def __init__(self, sessions: Sessions):
        self.sessions = sessions

    def begin(self):
        return self.sessions()

    def __call__(self):
        return self.sessions()


@dataclass
class Shop:
    scenario: Scenario
    sessions: Sessions
    tokens: list[str]
    at: datetime
    release_id: str

    async def request(self, method, path, body=None, *, customer=0, key=None):
        return await self.scenario.client.request(
            method,
            "/v1" + path,
            json=body,
            headers={
                "Authorization": f"Bearer {self.tokens[customer]}",
                "Idempotency-Key": str(key or uuid4()),
            },
        )

    async def address(self, customer=0, **changes):
        return good(
            await self.request(
                "POST", "/customer/addresses", address_fields(**changes), customer=customer
            ),
            201,
        )

    async def cart(self, qty=1, customer=0):
        address = await self.address(customer)
        cart = good(
            await self.request("POST", "/cart", {"address_id": address["id"]}, customer=customer),
            201,
        )
        if qty:
            cart = good(
                await self.request(
                    "POST",
                    f"/cart/{cart['id']}/items",
                    {
                        "sku_id": str(self.scenario.sku),
                        "quantity": qty,
                        "expected_revision": cart["revision"],
                    },
                    customer=customer,
                )
            )
        return cart

    async def quote(self, qty=1, customer=0):
        cart = await self.cart(qty, customer)
        return good(
            await self.request(
                "POST",
                "/checkout/quote",
                {
                    "cart_id": cart["id"],
                    "expected_revision": cart["revision"],
                },
                customer=customer,
            ),
            201,
        )

    async def place(self, quote, customer=0, key=None):
        return await self.request(
            "POST",
            "/orders",
            {
                "quote_id": quote["id"],
                "expected_revision": quote["cart_revision"],
            },
            customer=customer,
            key=key,
        )

    async def sweep(self, at=None):
        return await sweep_orders(uuid4(), at=at, session_factory=ScopedSessions(self.sessions))


async def setup_shop(
    s: Scenario,
    sessions: Sessions,
    *,
    orders=5,
    include_tax=True,
    price_end: datetime | None = None,
) -> Shop:
    now = datetime.now(UTC)
    await prepare_product(s)
    released = good(
        await s.lot_action("release", good(await s.lot_action("verify"))["decision_id"])
    )
    price = s.price_body()
    if price_end:
        price["ends_at"] = price_end.isoformat()
    good(await s.command(f"/manager/prices/{s.version}", price))
    good(await s.command(f"/manager/listings/{s.version}/enable", {"expected_revision": 1}))
    tokens = []
    async with sessions() as db:
        area = ServiceArea(code="COMMERCE", name="Commerce fixture")
        buyers = [User(account_type="CUSTOMER") for _ in range(2)]
        db.add_all([area, *buyers])
        await db.flush()
        db.add_all(
            [
                ServiceAreaPostalCode(service_area_id=area.id, postal_code="560001"),
                StoreServiceArea(store_id=s.store, service_area_id=area.id, priority=1),
            ]
        )
        for i, buyer in enumerate(buyers, 1):
            db.add(
                CustomerProfile(
                    user_id=buyer.id, phone_e164=f"+91981000000{i}", phone_verified_at=now
                )
            )
            await grant_role(db, user_id=buyer.id, role=RoleCode.CUSTOMER, request_id=uuid4())
            tokens.append((await start_session(db, buyer.id, "CUSTOMER", now)).access_token)
        version = await db.get(ProductVersion, s.version)
        day = (now + timedelta(hours=5, minutes=30)).date()
        await create_schedule(
            db,
            s.store,
            s.admin,
            uuid4(),
            ScheduleInput(
                effective_from=day - timedelta(days=1),
                effective_to=day + timedelta(days=10),
                expected_revision=0,
                reason="Test hours",
                intervals=[
                    {"weekday": day, "opens_at": "00:00", "closes_at": "24:00"} for day in range(7)
                ],
            ),
        )
        await create_policy(
            db,
            s.store,
            s.admin,
            uuid4(),
            CapacityInput(
                max_orders=orders,
                max_item_units=100,
                **period(now),
            ),
        )
        profile = await create_profile(
            db,
            s.admin,
            uuid4(),
            TaxProfileInput(
                classification_id=version.tax_classification_id,
                rate_basis_points=500,
                tax_inclusive=False,
                **period(now),
            ),
        )
        await create_rule(
            db,
            s.store,
            s.admin,
            uuid4(),
            FeeInput(
                service_area_id=area.id,
                tax_profile_id=profile.id,
                fee_paise=201,
                **period(now),
            ),
        )
        await create_store_context(
            db,
            s.store,
            s.admin,
            uuid4(),
            StoreTaxInput(
                origin_state="Karnataka",
                approved_postal_states={"560001": "Karnataka"},
                seller_registration_ref="TEST-REGISTRATION",
                review_reference="Fixture review",
                delivery_central_share_bps=5000,
                **period(now),
            ),
        )
        if include_tax:
            await create_product_profile(
                db,
                s.admin,
                uuid4(),
                ProductTaxInput(
                    classification_id=version.tax_classification_id,
                    hsn="1000",
                    cgst_bps=900,
                    sgst_bps=900,
                    igst_bps=1800,
                    tax_inclusive=True,
                    review_reference="Fixture review",
                    **period(now),
                ),
            )
    return Shop(s, sessions, tokens, now, released["decision_id"])


@pytest.fixture
async def shop(scenario: Scenario, concurrent_sessions: Sessions, monkeypatch, request) -> Shop:
    monkeypatch.setattr(settings, "commerce_checkout_enabled", True)
    return await setup_shop(scenario, concurrent_sessions, orders=getattr(request, "param", 5))


async def balances(s: Shop) -> tuple[int, int, int, int]:
    async with s.sessions() as db:
        summary = await db.get(StoreInventory, (s.scenario.store, s.scenario.sku))
        held = await db.scalar(select(func.coalesce(func.sum(CapacityWindow.held_orders), 0)))
        orders = await db.scalar(select(func.count()).select_from(Order))
        return summary.physical_on_hand, summary.reserved, int(held), orders


@pytest.fixture
def payment_secret(monkeypatch) -> str:
    secret = "integration-only-payment-webhook-secret"
    monkeypatch.setattr(settings, "checkout_payment_provider", "local")
    monkeypatch.setattr(settings, "checkout_payment_webhook_secret", SecretStr(secret))
    return secret


async def hosted_payment(shop: Shop):
    quote = await shop.quote()
    order = good(await shop.place(quote), 201)
    path = f"/orders/{order['id']}/payment-attempts"
    key = uuid4()
    attempt = good(await shop.request("POST", path, key=key), 201)
    assert good(await shop.request("POST", path, key=key), 201) == attempt
    assert_problem(await shop.request("POST", path, customer=1), 404, "ORDER_NOT_FOUND")
    return order, attempt, quote["payable_paise"]


def capture_notice(attempt: dict, amount: int, *, payment_id: str | None = None) -> dict:
    return {
        "event_id": uuid4().hex,
        "event_type": "CAPTURED",
        "capture": {
            "attempt_id": attempt["id"],
            "link_id": f"plink_{UUID(attempt['id']).hex}",
            "payment_id": payment_id or f"pay_{uuid4().hex}",
            "amount_paise": amount,
            "currency": "INR",
        },
    }


async def payment_webhook(shop: Shop, event: dict, secret: str):
    body = dumps(event, indent=2).encode()
    return await shop.scenario.client.post(
        "/v1/payments/webhooks/local",
        content=body,
        headers={"X-Payment-Signature": digest(secret.encode(), body, "sha256").hex()},
    )


async def test_signed_capture_confirms_order_and_only_once(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    another = good(await shop.request("POST", f"/orders/{order['id']}/payment-attempts"), 201)
    notice = capture_notice(attempt, total)
    failure = {
        "event_id": uuid4().hex,
        "event_type": "FAILED",
        "attempt": {
            "attempt_id": attempt["id"],
            "link_id": notice["capture"]["link_id"],
        },
    }
    good(await payment_webhook(shop, failure, payment_secret), 202)
    summary = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert summary["status"] == "PENDING"
    assert {row["state"] for row in summary["attempts"]} == {"FAILED", "OPEN"}
    assert_problem(
        await payment_webhook(shop, notice, "invalid-signing-secret"),
        401,
        "INVALID_PAYMENT_SIGNATURE",
    )
    retry = notice | {"event_id": uuid4().hex}
    responses = await gather(
        payment_webhook(shop, notice, payment_secret),
        payment_webhook(shop, retry, payment_secret),
        payment_webhook(shop, notice, payment_secret),
    )
    assert all(response.status_code == 202 for response in responses)
    late_failure = failure | {"event_id": uuid4().hex}
    good(await payment_webhook(shop, late_failure, payment_secret), 202)
    good(await payment_webhook(shop, capture_notice(another, total), payment_secret), 202)
    assert_problem(
        await payment_webhook(
            shop, notice | {"event_type": "FAILED", "capture": None}, payment_secret
        ),
        409,
        "PAYMENT_EVENT_ID_REUSED",
    )

    async with shop.sessions() as db:
        assert (await db.get(Order, UUID(order["id"]))).status == "CONFIRMED"
        stock = await db.scalar(select(Reservation))
        capacity = await db.scalar(select(CapacityAllocation))
        window = await db.get(CapacityWindow, capacity.window_id)
        assert (stock.generation, stock.state, capacity.state) == (1, "FIRM", "COMMITTED")
        assert (window.held_orders, window.committed_orders) == (0, 1)
        assert set(await db.scalars(select(PaymentCapture.outcome))) == {
            "CONFIRMED",
            "DUPLICATE_CAPTURE",
        }
        assert await db.scalar(select(func.count()).select_from(PaymentEvent)) == 5
        refund = await db.scalar(select(RefundRequest))
        assert (refund.amount_paise, refund.state) == (total, "REQUESTED")


async def test_cancelled_order_and_wrong_amount_do_not_confirm(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    good(await payment_webhook(shop, capture_notice(attempt, total - 1), payment_secret), 202)
    good(
        await shop.request(
            "POST", f"/orders/{order['id']}/cancel", {"expected_revision": order["revision"]}
        )
    )
    good(await payment_webhook(shop, capture_notice(attempt, total), payment_secret), 202)
    async with shop.sessions() as db:
        assert (await db.get(Order, UUID(order["id"]))).status == "CANCELLED"
        assert (await db.scalar(select(Reservation))).state == "RELEASED"
        assert (await db.scalar(select(CapacityAllocation))).state == "RELEASED"
        assert sorted(await db.scalars(select(RefundRequest.amount_paise))) == [total - 1, total]


@pytest.mark.parametrize("within_grace", [True, False])
async def test_late_capture_requires_a_new_generation(
    shop: Shop, payment_secret: str, within_grace: bool
):
    order, attempt, total = await hosted_payment(shop)
    deadline = datetime.fromisoformat(order["reservation_deadline"])
    at = deadline + (timedelta(seconds=1) if within_grace else timedelta(minutes=16))
    notice = ProviderNotice.model_validate(capture_notice(attempt, total))
    async with shop.sessions() as db:
        event = await record_notice(
            db, "local", notice, sha256(notice.model_dump_json().encode()).hexdigest(), at=at
        )
        expected = "CONFIRMED" if within_grace else "LATE_PAYMENT_GRACE_ENDED"
        assert event.outcome == expected
    async with shop.sessions() as db:
        rows = list(await db.scalars(select(Reservation).order_by(Reservation.generation)))
        assert [(row.generation, row.state) for row in rows] == (
            [(1, "EXPIRED"), (2, "FIRM")] if within_grace else [(1, "EXPIRED")]
        )
        assert (await db.get(Order, UUID(order["id"]))).status == (
            "CONFIRMED" if within_grace else "CANCELLED"
        )
        assert (await db.scalar(select(func.count()).select_from(RefundRequest))) == (
            0 if within_grace else 1
        )


async def test_late_capture_without_stock_goes_to_refund(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    at = datetime.fromisoformat(order["reservation_deadline"]) + timedelta(seconds=1)
    assert await shop.sweep(at) == 1
    good(await shop.place(await shop.quote(12, customer=1), customer=1), 201)
    notice = ProviderNotice.model_validate(capture_notice(attempt, total))
    async with shop.sessions() as db:
        event = await record_notice(
            db, "local", notice, sha256(notice.model_dump_json().encode()).hexdigest(), at=at
        )
        assert event.outcome == "STOCK_UNAVAILABLE"
    async with shop.sessions() as db:
        assert (await db.get(Order, UUID(order["id"]))).status == "CANCELLED"
        assert (await db.scalar(select(RefundRequest))).amount_paise == total
    assert await balances(shop) == (12, 12, 1, 2)


async def test_expiry_and_capture_contend_for_the_same_reservation(shop: Shop, payment_secret: str):
    order, attempt, amount = await hosted_payment(shop)
    at = datetime.fromisoformat(order["reservation_deadline"]) + timedelta(seconds=1)
    notice = ProviderNotice.model_validate(capture_notice(attempt, amount))

    async def capture():
        async with shop.sessions() as db:
            return await record_notice(
                db, "local", notice, sha256(notice.model_dump_json().encode()).hexdigest(), at=at
            )

    expired, event = await gather(shop.sweep(at), capture())
    assert expired in (0, 1)
    assert event.outcome == "CONFIRMED"
    async with shop.sessions() as db:
        holds = list(await db.scalars(select(Reservation).order_by(Reservation.generation)))
        assert [(hold.generation, hold.state) for hold in holds] == [(1, "EXPIRED"), (2, "FIRM")]
        assert (await db.get(Order, UUID(order["id"]))).status == "CONFIRMED"
        assert await db.scalar(select(func.count()).select_from(RefundRequest)) == 0
    assert await balances(shop) == (12, 1, 0, 1)


async def test_wrong_currency_requires_refund_review(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    event = capture_notice(attempt, total)
    event["capture"]["currency"] = "USD"
    good(await payment_webhook(shop, event, payment_secret), 202)
    active = good(await shop.request("GET", f"/orders/{order['id']}"))
    assert active["status"] == "PENDING_PAYMENT"
    payment = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert payment["status"] == "REFUND_FAILED"
    assert payment["captures"][0]["refunds"][0]["state"] == "REVIEW"


async def test_refund_setup_concurrency_timeout_and_settlement(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    good(await payment_webhook(shop, capture_notice(attempt, total), payment_secret), 202)
    store = shop.scenario.store
    other = shop.scenario.other_store
    router = f"/manager/stores/{store}/orders/{order['id']}/payment"
    payment = good(await shop.scenario.client.get("/v1" + router))
    capture = payment["captures"][0]["id"]
    path = f"/v1/manager/stores/{store}/payment-captures/{capture}/refunds"
    body = {"amount_paise": total - 100, "reason": "SUPPORT_APPROVED"}
    key = {"Idempotency-Key": str(uuid4())}
    wrong_store = path.replace(str(store), str(other))
    assert_problem(
        await shop.scenario.client.post(wrong_store, json=body, headers=key),
        403,
        "STORE_SCOPE_DENIED",
    )
    first, second = await gather(
        shop.scenario.client.post(path, json=body, headers=key),
        shop.scenario.client.post(path, json=body, headers={"Idempotency-Key": str(uuid4())}),
    )
    refund = good(first, 201) if first.status_code == 201 else good(second, 201)
    denied = second if first.status_code == 201 else first
    assert_problem(denied, 409, "REFUND_AMOUNT_EXCEEDS_CAPTURE")
    winner_key = {
        "Idempotency-Key": str(
            (first if first.status_code == 201 else second).request.headers["Idempotency-Key"]
        )
    }
    assert good(await shop.scenario.client.post(path, json=body, headers=winner_key), 201) == refund

    class TimeoutOnce(LocalHostedProvider):
        tried: list[UUID] = []

        async def create_refund(self, payment_id, amount, request_id):
            self.tried.append(request_id)
            if len(self.tried) == 1:
                raise CommandProblem(503, "PAYMENT_PROVIDER_UNAVAILABLE")
            return await super().create_refund(payment_id, amount, request_id)

    gateway = TimeoutOnce(payment_secret)
    sessions = ScopedSessions(shop.sessions)
    assert await process_refunds(sessions, gateway) == 0
    assert await process_refunds(sessions, gateway) == 0
    async with shop.sessions() as db:
        record = await db.get(RefundAttempt, UUID(refund["id"]))
        assert record.last_error == "PAYMENT_PROVIDER_UNAVAILABLE"
        assert (await db.get(RefundRequest, record.refund_id)).state == "PROCESSING"
        record.last_tried_at -= timedelta(minutes=2)
    assert await process_refunds(sessions, gateway) == 1
    assert gateway.tried == [UUID(refund["id"])] * 2
    payment = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert payment["status"] == "PARTIALLY_REFUNDED"
    async with shop.sessions() as db:
        order_item_id = await db.scalar(select(OrderItem.id))
    remainder = good(
        await shop.scenario.client.post(
            path,
            json=body
            | {
                "amount_paise": 100,
                "items": [{"order_item_id": str(order_item_id), "amount_paise": 100}],
            },
            headers={"Idempotency-Key": str(uuid4())},
        ),
        201,
    )

    class InterruptedRefund(LocalHostedProvider):
        def __init__(self, secret):
            super().__init__(secret)
            self.observations = {}
            self.calls = []

        async def create_refund(self, payment_id, amount, request_id):
            self.calls.append((payment_id, amount, request_id))
            if request_id in self.observations:
                return self.observations[request_id]
            self.observations[request_id] = await super().create_refund(
                payment_id, amount, request_id
            )
            raise CancelledError

    interrupted = InterruptedRefund(payment_secret)
    with pytest.raises(CancelledError):
        await process_refunds(sessions, interrupted)
    identifier = UUID(remainder["id"])
    async with shop.sessions() as db:
        claim = await db.get(RefundAttempt, identifier)
        assert claim.remote_refund_id is None
        assert (await db.get(RefundRequest, identifier)).state == "PROCESSING"
        claim.last_tried_at -= timedelta(minutes=2)
    assert await process_refunds(sessions, interrupted) == 1
    assert len(interrupted.observations) == 1
    assert interrupted.calls == [interrupted.calls[0]] * 2
    assert interrupted.calls[0][2] == identifier
    assert await process_refunds(sessions, interrupted) == 0
    assert good(await shop.request("GET", f"/orders/{order['id']}/payment"))["status"] == "REFUNDED"
    async with shop.sessions() as db:
        allocation = await db.scalar(select(RefundItemAllocation))
        assert (allocation.order_item_id, allocation.amount_paise) == (order_item_id, 100)


async def test_reconciliation_uses_same_verified_capture_path(shop: Shop, payment_secret: str):
    order, attempt, total = await hosted_payment(shop)
    unseen = ProviderNotice.model_validate(capture_notice(attempt, total)).capture

    class LookupProvider(LocalHostedProvider):
        async def lookup_captures(self, attempt_id, link_id):
            assert (unseen.attempt_id, unseen.link_id) == (attempt_id, link_id)
            return [unseen]

    provider = LookupProvider(payment_secret)
    assert await reconcile_payments(ScopedSessions(shop.sessions), provider) == 1
    assert await reconcile_payments(ScopedSessions(shop.sessions), provider) == 0
    async with shop.sessions() as db:
        result = await db.scalar(select(PaymentReconciliation))
        assert (result.outcome, result.capture_count) == ("CHECKED", 1)
    assert good(await shop.request("GET", f"/orders/{order['id']}/payment"))["status"] == "PAID"


@pytest.fixture
async def call_desk(shop: Shop, monkeypatch):
    monkeypatch.setattr(settings, "assisted_checkout_enabled", True)
    async with shop.sessions() as db:
        agents = [User(account_type="STAFF"), User(account_type="STAFF")]
        db.add_all(agents)
        await db.flush()
        for agent in agents:
            await grant_role(
                db,
                user_id=agent.id,
                role=RoleCode.CALL_DESK_AGENT,
                store_id=shop.scenario.store,
                request_id=uuid4(),
            )
    shop.scenario.actor = agents[0].id
    prefix = uuid4().hex
    limiter = assisted_router.allow_attempts

    async def limit(client, namespace, limits, seconds):
        return await limiter(client, f"{namespace}:{prefix}", limits, seconds)

    async with Redis.from_url(settings.redis_url) as redis:
        monkeypatch.setattr(assisted_router, "login_redis", redis)
        monkeypatch.setattr(assisted_router, "allow_attempts", limit)
        yield agents


def call_path(shop: Shop) -> str:
    return f"/v1/call-desk/stores/{shop.scenario.store}/assisted"


async def desk_post(shop: Shop, path: str, body: dict, key: UUID | None = None):
    return await shop.scenario.client.post(
        call_path(shop) + path, json=body, headers={"Idempotency-Key": str(key or uuid4())}
    )


async def consented_desk_quote(shop: Shop, *, quantity: int = 2):
    customer_address = await shop.address()
    other_address = await shop.address(customer=1)
    await shop.cart(1)
    lookup = good(await desk_post(shop, "/lookup", {"phone_e164": "+919810000001"}))
    assert set(lookup) == {"id", "expires_at", "consented_at"}
    base = f"/{lookup['id']}"
    assert_problem(
        await desk_post(shop, base + "/address", {"address_id": customer_address["id"]}),
        409,
        "ASSISTED_CONSENT_REQUIRED",
    )
    consent = {"identity_confirmed": True, "customer_consented": True, "call_ref": "CALL-TEST-431"}
    assert good(await desk_post(shop, base + "/consent", consent))["consented_at"]
    addresses = good(await shop.scenario.client.get(call_path(shop) + base + "/addresses"))
    assert {row["id"] for row in addresses} >= {customer_address["id"]}
    assert all("contact_phone" not in row and "recipient_name" not in row for row in addresses)
    assert_problem(
        await desk_post(shop, base + "/address", {"address_id": other_address["id"]}),
        404,
        "ADDRESS_NOT_FOUND",
    )
    cart = good(
        await desk_post(shop, base + "/address", {"address_id": customer_address["id"]}), 201
    )
    cart = good(
        await desk_post(
            shop,
            base + f"/items/{shop.scenario.sku}",
            {"action": "add", "quantity": quantity, "expected_revision": cart["revision"]},
        )
    )
    assert good(await shop.request("GET", "/cart"))["id"] != cart["id"]
    quote = good(
        await desk_post(shop, base + "/quote", {"expected_revision": cart["revision"]}), 201
    )
    assert_problem(await shop.place(quote), 404, "QUOTE_NOT_FOUND")
    assert_problem(
        await shop.request("GET", f"/checkout/quote/{quote['id']}"), 404, "QUOTE_NOT_FOUND"
    )
    confirmation = {
        "quote_id": quote["id"],
        "expected_revision": quote["cart_revision"],
        "customer_confirmed": True,
        "payable_paise": quote["payable_paise"],
        "mode": "HOSTED_SMS",
    }
    return base, confirmation


async def test_exact_phone_lookup_rate_limit_scope_and_audit(shop: Shop, call_desk, monkeypatch):
    assert (
        await shop.scenario.client.get(call_path(shop) + "/lookup?phone_e164=%2B919810000000")
    ).status_code == 405
    assert_problem(
        await desk_post(shop, "/lookup", {"phone_e164": "+919810000099"}),
        404,
        "ASSISTED_CUSTOMER_NOT_FOUND",
    )
    lookup = good(await desk_post(shop, "/lookup", {"phone_e164": "+919810000001"}))
    assert (await desk_post(shop, "/lookup", {"phone_e164": "981000"})).status_code == 422
    shop.scenario.actor = call_desk[1].id
    assert_problem(
        await shop.scenario.client.get(call_path(shop) + f"/{lookup['id']}/addresses"),
        404,
        "ASSISTED_SESSION_NOT_FOUND",
    )

    async def rate_denied(*args):
        return False

    monkeypatch.setattr(assisted_router, "allow_attempts", rate_denied)
    assert_problem(
        await desk_post(shop, "/lookup", {"phone_e164": "+919810000001"}),
        429,
        "ASSISTED_LOOKUP_RATE_LIMIT",
    )
    async with shop.sessions() as db:
        entries = list(
            await db.scalars(select(AuditEvent).where(AuditEvent.action == "assisted.lookup"))
        )
        assert len(entries) == 3
        assert all("981000" not in str(event.facts) for event in entries)


async def test_assisted_cancel_session(shop: Shop, call_desk):
    s = shop.scenario
    lookup = good(await desk_post(shop, "/lookup", {"phone_e164": "+919810000001"}))
    path = f"/sessions/{lookup['id']}/cancel"
    s.actor = call_desk[1].id
    assert_problem(await desk_post(shop, path, {}), 404, "ASSISTED_SESSION_NOT_FOUND")
    s.actor = call_desk[0].id
    key = uuid4()
    closed = good(await desk_post(shop, path, {}, key))
    assert good(await desk_post(shop, path, {}, key)) == closed
    assert good(await s.client.get(call_path(shop) + "/sessions")) == []
    assert_problem(
        await s.client.get(call_path(shop) + f"/sessions/{lookup['id']}"),
        409, "ASSISTED_SESSION_CANCELLED",
    )
    base, confirmation = await consented_desk_quote(shop)
    good(await desk_post(shop, f"/sessions{base}/cancel", {}))
    assert_problem(
        await desk_post(shop, base + "/orders", confirmation), 409, "ASSISTED_SESSION_CANCELLED"
    )
    async with shop.sessions() as db:
        events = await db.scalars(
            select(AuditEvent).where(AuditEvent.action == "assisted.session_cancel")
        )
        assert len(events.all()) == 2


async def test_assisted_order_and_sms_intent_use_phone_hold(
    shop: Shop, call_desk, payment_secret: str
):
    base, confirmation = await consented_desk_quote(shop)
    assert_problem(
        await desk_post(shop, base + "/orders", confirmation | {"payable_paise": 1}),
        409,
        "ASSISTED_TOTAL_CHANGED",
    )
    key = uuid4()
    order = good(await desk_post(shop, base + "/orders", confirmation, key), 201)
    assert_problem(
        await desk_post(shop, f"/sessions{base}/cancel", {}), 409, "ASSISTED_ORDER_ALREADY_PLACED"
    )
    assert good(await desk_post(shop, base + "/orders", confirmation, key), 201) == order
    assert (order["status"], order["payment_link_queued"]) == ("PENDING_PAYMENT", True)
    order_id = UUID(order["id"])
    async with shop.sessions() as db:
        placed = await db.get(Order, order_id)
        assert placed.channel == "PHONE"
        assert (placed.reservation_deadline - placed.created_at) == timedelta(minutes=30)
        message = await db.get(AssistedPaymentMessage, order_id)
        assert message.state == "QUEUED"
        session = await db.get(AssistedOrderSession, message.session_id)
        assert (session.order_id, session.agent_id) == (order_id, call_desk[0].id)

    class RecordingSender:
        messages = []

        async def submit(self, phone, hosted_url, message_id):
            self.messages.append((phone, hosted_url, message_id))

    sender = RecordingSender()
    sessions = ScopedSessions(shop.sessions)
    provider = LocalHostedProvider(payment_secret)
    assert await deliver_payment_links(sessions, provider, sender) == 1
    assert await deliver_payment_links(sessions, provider, sender) == 0
    assert len(sender.messages) == 1
    assert sender.messages[0][0] == "+919810000001"
    async with shop.sessions() as db:
        message = await db.get(AssistedPaymentMessage, order_id)
        assert message.state == "SENT" and message.attempt_id is not None


async def test_assisted_pay_at_door_is_firm_and_collection_due(shop: Shop, call_desk, monkeypatch):
    base, confirmation = await consented_desk_quote(shop)
    confirmation["mode"] = "PAY_AT_DOOR"
    assert_problem(
        await desk_post(shop, base + "/orders", confirmation), 403, "PAY_AT_DOOR_DISABLED"
    )
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [shop.scenario.store])
    order = good(await desk_post(shop, base + "/orders", confirmation), 201)
    assert (order["status"], order["payment_status"], order["payment_link_queued"]) == (
        "CONFIRMED",
        "COLLECTION_DUE",
        False,
    )
    async with shop.sessions() as db:
        order_id = UUID(order["id"])
        collection = await db.get(DoorCollection, order_id)
        assert (collection.amount_paise, collection.state) == (
            confirmation["payable_paise"],
            "COLLECTION_DUE",
        )
        assert (await db.scalar(select(Reservation))).state == "FIRM"
        assert (await db.scalar(select(CapacityAllocation))).state == "COMMITTED"
        assert await db.get(AssistedPaymentMessage, order_id) is None
        assert await db.scalar(select(func.count()).select_from(PaymentCapture)) == 0
        due = collection.due_at
    assert good(await shop.request("GET", f"/orders/{order['id']}"))["channel"] == "PHONE"
    pay = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert (pay["status"], pay["door_payment"]) == ("COLLECTION_DUE", None)
    await shop.sweep(due + timedelta(seconds=1))
    async with shop.sessions() as db:
        codes = list(await db.scalars(select(OrderException.code)))
        assert "PAY_AT_DOOR_COLLECTION_OVERDUE" not in codes
        # An undelivered order cannot have overdue doorstep collection yet.
        (await db.get(Order, order_id)).status = "DELIVERY_FAILED"
    from app.modules.assisted_orders.maintenance import maintain_assisted_due

    await maintain_assisted_due(ScopedSessions(shop.sessions), due + timedelta(days=1), uuid4())
    async with shop.sessions() as db:
        assert "PAY_AT_DOOR_COLLECTION_OVERDUE" in list(
            await db.scalars(select(OrderException.code).where(OrderException.order_id == order_id))
        )


async def test_online_and_assisted_compete_for_the_same_final_stock(shop: Shop, call_desk):
    base, confirmation = await consented_desk_quote(shop, quantity=12)
    quote = await shop.quote(12, customer=1)
    online_key, phone_key = uuid4(), uuid4()
    online, phone = await gather(
        shop.place(quote, 1, key=online_key),
        desk_post(shop, base + "/orders", confirmation, phone_key),
    )
    assert sorted([online.status_code, phone.status_code]) == [201, 409]
    assert_problem(online if online.status_code == 409 else phone, 409, "STOCK_UNAVAILABLE")
    if online.status_code == 201:
        assert good(await shop.place(quote, 1, key=online_key), 201) == good(online, 201)
    else:
        replay = await desk_post(shop, base + "/orders", confirmation, phone_key)
        assert good(replay, 201) == good(phone, 201)
    assert await balances(shop) == (12, 12, 1, 1)


async def test_online_and_assisted_reject_an_expired_lot(shop: Shop, call_desk):
    base, confirmation = await consented_desk_quote(shop)
    quote = await shop.quote(2, customer=1)
    async with shop.sessions() as db:
        lot = await db.get(Lot, shop.scenario.lot)
        lot.expires_on = date.today() - timedelta(days=1)
    online, phone = await gather(
        shop.place(quote, 1), desk_post(shop, base + "/orders", confirmation)
    )
    assert_problem(online, 409, "STOCK_UNAVAILABLE")
    assert_problem(phone, 409, "STOCK_UNAVAILABLE")
    assert await balances(shop) == (12, 0, 0, 0)


@pytest.fixture
def shared_capacity_deadline(shop: Shop, monkeypatch):
    # Both channels must quote the same delivery window to contend for capacity.
    class QuoteClock(datetime):
        @classmethod
        def now(cls, tz):
            return shop.at

    monkeypatch.setattr(quote_service, "datetime", QuoteClock)
    monkeypatch.setattr(settings, "assisted_hold_minutes", settings.checkout_hold_minutes)


@pytest.mark.parametrize("shop", [1], indirect=True)
async def test_online_and_assisted_compete_for_the_same_final_capacity(
    shop: Shop, call_desk, shared_capacity_deadline
):
    base, confirmation = await consented_desk_quote(shop, quantity=1)
    quote = await shop.quote(1, customer=1)
    async with shop.sessions() as db:
        assisted = await db.get(quote_service.CheckoutQuote, UUID(confirmation["quote_id"]))
        assert assisted.window_start == datetime.fromisoformat(quote["window_start"])
    online, phone = await gather(
        shop.place(quote, 1), desk_post(shop, base + "/orders", confirmation)
    )
    assert sorted([online.status_code, phone.status_code]) == [201, 409]
    assert_problem(online if online.status_code == 409 else phone, 409, "CAPACITY_UNAVAILABLE")
    assert await balances(shop) == (12, 1, 1, 1)


async def test_online_and_assisted_reconcile_a_concurrent_store_closure(
    shop: Shop, call_desk, shared_capacity_deadline
):
    base, confirmation = await consented_desk_quote(shop, quantity=1)
    quote = await shop.quote(1, customer=1)

    async def close_store():
        async with shop.sessions() as db:
            return await create_closure(
                db,
                shop.scenario.store,
                shop.scenario.admin,
                uuid4(),
                EffectiveConfig(
                    starts_at=datetime.fromisoformat(quote["window_start"]),
                    ends_at=shop.at + timedelta(days=8),
                    expected_revision=0,
                    reason="Operational safety test",
                ),
            )

    online, phone, _ = await gather(
        shop.place(quote, 1), desk_post(shop, base + "/orders", confirmation), close_store()
    )
    assert online.status_code in (201, 409)
    assert phone.status_code in (201, 409)
    await shop.sweep()
    assert await balances(shop) == (12, 0, 0, sum(r.status_code == 201 for r in (online, phone)))


async def test_partial_cart_only_buys_available_items(shop: Shop, monkeypatch):
    from app.modules.catalogue.models import Sku
    from app.modules.orders.models import CartItem

    cart = await shop.cart()
    saved = uuid4()
    async with shop.sessions() as db:
        original = await db.get(Sku, shop.scenario.sku)
        db.add(Sku(id=saved, product_id=original.product_id, sku_code="UNAVAILABLE-TEST"))
        await db.flush()
        db.add(CartItem(
            cart_id=UUID(cart["id"]), sku_id=saved, quantity=3, advisory_price_paise=1500,
            display_snapshot={"name": "Saved pack", "store_id": str(shop.scenario.store)},
        ))
        await db.flush()
    body = {"cart_id": cart["id"], "expected_revision": cart["revision"]}
    path = "/checkout/quote"
    assert_problem(await shop.request("POST", path, body), 409, "STOCK_UNAVAILABLE")
    body["excluded_sku_ids"] = [str(shop.scenario.sku)]
    assert_problem(await shop.request("POST", path, body), 409, "QUOTE_CART_CHANGED")
    body["excluded_sku_ids"] = [str(saved)]
    monkeypatch.setattr(settings, "customer_pay_at_door_store_ids", [shop.scenario.store])
    quote = good(await shop.request("POST", path, body), 201)
    assert len(quote["lines"]) == 1
    assert quote["lines"][0]["sku_id"] == str(shop.scenario.sku)
    good(await shop.request("POST", "/orders", {
        "quote_id": quote["id"], "expected_revision": quote["cart_revision"],
        "payment_mode": "PAY_AT_DOOR",
    }), 201)
    remaining = good(await shop.request("GET", "/cart"))
    assert len(remaining["items"]) == 1
    line = remaining["items"][0]
    assert line["name"] == "Saved pack" and line["status"] == "UNAVAILABLE"
    assert line["quantity"] == 3 and line["sku_id"] == str(saved)
    good(await shop.request("POST", f"/cart/{cart['id']}/items/{saved}/remove",
                            {"expected_revision": remaining["revision"]}))
    assert not good(await shop.request("GET", "/cart"))["items"]


async def test_cart_ownership_duplicates_revisions_and_advisory_quote(shop: Shop):
    s = shop
    cart = await s.cart(2)
    resource = f"/cart/{cart['id']}/items"
    body = {"sku_id": str(s.scenario.sku), "quantity": 3, "expected_revision": cart["revision"]}
    assert_problem(await s.request("POST", resource, body, customer=1), 404, "CART_NOT_FOUND")
    assert_problem(await s.request("POST", resource, body), 409, "CART_SKU_ALREADY_EXISTS")
    assert_problem(
        await s.request("POST", resource, body | {"expected_revision": 1}),
        409,
        "CART_REVISION_CONFLICT",
    )
    assert await balances(s) == (12, 0, 0, 0)
    quote = good(
        await s.request(
            "POST",
            "/checkout/quote",
            {
                "cart_id": cart["id"],
                "expected_revision": cart["revision"],
            },
        ),
        201,
    )
    assert quote["payable_paise"] == 9211 and quote["tax_added_paise"] == 10
    assert quote["lines"][0]["tax"]["tax_paise"] == 1373
    assert await balances(s) == (12, 0, 0, 0)
    async with s.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CapacityWindow)) == 0
    assert_problem(
        await s.request("GET", f"/checkout/quote/{quote['id']}", customer=1), 404, "QUOTE_NOT_FOUND"
    )


async def test_address_revision_and_cart_selection_invalidate_quote(shop: Shop):
    s = shop
    quote = await s.quote()
    good(
        await s.request(
            "PUT",
            f"/customer/addresses/{quote['address_id']}",
            address_fields(street="Changed Street") | {"expected_revision": 1},
        )
    )
    assert_problem(await s.place(quote), 409, "QUOTE_ADDRESS_CHANGED")
    alternative = await s.address(street="Alternative")
    body = {"expected_revision": quote["cart_revision"], "address_id": alternative["id"]}
    good(await s.request("PUT", f"/cart/{quote['cart_id']}/address", body))
    assert_problem(await s.place(quote), 409, "CART_REVISION_CONFLICT")
    assert await balances(s) == (12, 0, 0, 0)


@pytest.mark.parametrize("environment,flag", [("test", False), ("production", True)])
async def test_checkout_is_explicitly_nonproduction(shop: Shop, monkeypatch, environment, flag):
    quote = await shop.quote()
    monkeypatch.setattr(settings, "app_env", environment)
    monkeypatch.setattr(settings, "commerce_checkout_enabled", flag)
    assert_problem(await shop.place(quote), 403, "CHECKOUT_DISABLED")
    assert await balances(shop) == (12, 0, 0, 0)


async def test_expired_quote_and_missing_effective_tax(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    monkeypatch,
):
    s = await setup_shop(scenario, concurrent_sessions, include_tax=False)
    cart = await s.cart()
    body = {"cart_id": cart["id"], "expected_revision": cart["revision"]}
    assert_problem(
        await s.request("POST", "/checkout/quote", body), 409, "TAX_CONFIGURATION_REQUIRED"
    )
    async with concurrent_sessions() as db:
        version = await db.get(ProductVersion, scenario.version)
        await create_product_profile(
            db,
            scenario.admin,
            uuid4(),
            ProductTaxInput(
                classification_id=version.tax_classification_id,
                hsn="1000",
                cgst_bps=0,
                sgst_bps=0,
                igst_bps=0,
                tax_inclusive=True,
                review_reference="Reviewed test",
                **period(s.at),
            ),
        )
    quote = good(await s.request("POST", "/checkout/quote", body), 201)
    expired = datetime.fromisoformat(quote["expires_at"]) + timedelta(seconds=1)

    class Clock(datetime):
        @classmethod
        def now(cls, tz):
            return expired

    monkeypatch.setattr(settings, "commerce_checkout_enabled", True)
    monkeypatch.setattr(checkout_service, "datetime", Clock)
    assert_problem(await s.place(quote), 409, "QUOTE_EXPIRED")


async def test_changed_effective_price_rolls_back_window_and_order(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    monkeypatch,
):
    now = datetime.now(UTC)
    aligned = now.replace(minute=now.minute // 30 * 30, second=0, microsecond=0)
    quoted_at = aligned + timedelta(minutes=31)
    boundary = quoted_at + timedelta(minutes=1)
    s = await setup_shop(scenario, concurrent_sessions, price_end=boundary)

    class QuoteClock(datetime):
        @classmethod
        def now(cls, tz):
            return quoted_at

    monkeypatch.setattr(quote_service, "datetime", QuoteClock)
    quote = await s.quote()
    good(
        await scenario.command(
            f"/manager/prices/{scenario.version}",
            {
                "price_paise": 4400,
                "expected_revision": 2,
                "starts_at": boundary.isoformat(),
                "ends_at": (boundary + timedelta(days=1)).isoformat(),
            },
        )
    )

    class Clock(datetime):
        @classmethod
        def now(cls, tz):
            return boundary + timedelta(seconds=1)

    monkeypatch.setattr(settings, "commerce_checkout_enabled", True)
    monkeypatch.setattr(checkout_service, "datetime", Clock)
    assert_problem(await s.place(quote), 409, "PRICE_CHANGED")
    assert await balances(s) == (12, 0, 0, 0)


async def test_checkout_snapshots_replay_order_authorization_and_database_immutability(shop: Shop):
    s = shop
    quote = await s.quote(3)
    key = uuid4()
    order = good(await s.place(quote, key=key), 201)
    assert await balances(s) == (12, 3, 1, 1)
    assert order == good(await s.place(quote, key=key), 201)
    assert_problem(await s.place(quote), 409, "QUOTE_ALREADY_ACCEPTED")
    assert_problem(
        await s.place(quote | {"cart_revision": 3}, key=key), 409, "IDEMPOTENCY_CONFLICT"
    )
    assert_problem(
        await s.request("GET", f"/orders/{order['id']}", customer=1), 404, "ORDER_NOT_FOUND"
    )
    assert_problem(
        await s.scenario.client.get(f"/v1/manager/stores/{s.scenario.other_store}/orders"),
        403,
        "STORE_SCOPE_DENIED",
    )
    good(
        await s.request(
            "PUT",
            f"/customer/addresses/{quote['address_id']}",
            address_fields(street="New street") | {"expected_revision": 1},
        )
    )
    history = good(await s.request("GET", f"/orders/{order['id']}"))
    assert history["address"]["street"] == "Market Road"
    assert history["items"][0]["unit_price_paise"] == 4500
    assert history["history"][0]["to_status"] == "PENDING_PAYMENT"
    for sql in (
        "UPDATE orders SET payable_paise = payable_paise + 1",
        "UPDATE order_items SET unit_price_paise = unit_price_paise - 1",
        "DELETE FROM checkout_quotes",
        "DELETE FROM order_state_history",
    ):
        with pytest.raises(DBAPIError, match="immutable|append-only"):
            async with s.sessions() as db:
                await db.execute(text(sql))


async def test_two_customers_competing_for_last_stock_have_one_complete_order(shop: Shop):
    quotes = await gather(shop.quote(12), shop.quote(12, 1))
    results = await gather(shop.place(quotes[0]), shop.place(quotes[1], 1))
    assert sorted(response.status_code for response in results) == [201, 409]
    assert_problem(next(x for x in results if x.status_code == 409), 409, "STOCK_UNAVAILABLE")
    assert await balances(shop) == (12, 12, 1, 1)


async def test_two_customers_competing_for_last_capacity_have_one_complete_order(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    monkeypatch,
):
    monkeypatch.setattr(settings, "commerce_checkout_enabled", True)
    s = await setup_shop(scenario, concurrent_sessions, orders=1)
    a, b = await gather(s.quote(), s.quote(customer=1))
    assert a["window_start"] == b["window_start"]
    results = await gather(s.place(a), s.place(b, 1))
    assert sorted(response.status_code for response in results) == [201, 409]
    assert_problem(next(x for x in results if x.status_code == 409), 409, "CAPACITY_UNAVAILABLE")
    assert await balances(s) == (12, 1, 1, 1)


async def test_counter_and_window_writes_roll_back_when_allocation_fails(shop: Shop):
    quote = await shop.quote(2)
    async with shop.sessions() as db:
        await db.execute(
            text("""
            CREATE FUNCTION fail_test_allocation() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN RAISE EXCEPTION 'test allocation failed'; END;
            $$
        """)
        )
        await db.execute(
            text("""
            CREATE TRIGGER fail_test_allocation BEFORE INSERT ON reservation_allocations
            FOR EACH ROW EXECUTE FUNCTION fail_test_allocation()
        """)
        )
    with pytest.raises(DBAPIError, match="test allocation failed"):
        await shop.place(quote)
    assert await balances(shop) == (12, 0, 0, 0)
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CapacityWindow)) == 0
        assert (
            await db.scalar(
                select(func.count())
                .select_from(StockMovement)
                .where(
                    StockMovement.kind == "RESERVE",
                )
            )
            == 0
        )
        await db.execute(text("DROP TRIGGER fail_test_allocation ON reservation_allocations"))
    good(await shop.place(quote), 201)


async def _another_lot(s: Shop, *, expiry_days=5, mrp=5000, qty=6, release=True):
    fixture = s.scenario
    async with s.sessions() as db:
        receipt = await post_receipt(
            db,
            ActorContext(fixture.receiver),
            ReceiptSubmission(
                store_id=fixture.store,
                supplier_id=fixture.supplier,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=fixture.version,
                        bin_id=fixture.bin_id,
                        batch_no=f"B-{uuid4()}",
                        expires_on=date.today() + timedelta(days=expiry_days),
                        pack_mrp_paise=mrp,
                        quantity=qty,
                    )
                ],
            ),
        )
        lot_id = receipt.lot_ids[0]
    if release:
        original = fixture.lot
        fixture.lot = lot_id
        try:
            verified = good(await fixture.lot_action("verify"))
            good(await fixture.lot_action("release", verified["decision_id"]))
        finally:
            fixture.lot = original
    return lot_id


async def test_fefo_and_deterministic_bins_keep_reservation_counters_in_sync(shop: Shop):
    s = shop
    early = await _another_lot(s)
    await _another_lot(s, mrp=4999, release=False)
    low_bin = UUID(int=1)
    async with s.sessions() as db:
        db.add(Bin(id=low_bin, store_id=s.scenario.store, code="B-LOW"))
        await db.flush()
        stock = await lock_custody(db, s.scenario.store, early)
        before = stock.snapshot()
        await bin_transfer(db, stock, s.scenario.bin_id, low_bin, 2, None)
        await record_movement(
            db,
            stock,
            before,
            kind="BIN_MOVE",
            reason="TEST",
            request_id=uuid4(),
            operation_id=uuid4(),
            actor_id=s.scenario.receiver,
        )
    good(await s.place(await s.quote(8)), 201)
    async with s.sessions() as db:
        reservations = list(
            await db.scalars(
                select(ReservationAllocation).order_by(
                    ReservationAllocation.created_at,
                    ReservationAllocation.lot_id,
                    ReservationAllocation.bin_id,
                )
            )
        )
        by_bin = {(line.lot_id, line.bin_id): line.remaining for line in reservations}
        assert by_bin == {
            (early, low_bin): 2,
            (early, s.scenario.bin_id): 4,
            (s.scenario.lot, s.scenario.bin_id): 2,
        }
        for row in await db.scalars(select(LotBinBalance)):
            assert row.reserved == by_bin.get((row.lot_id, row.bin_id), 0)
    assert await balances(s) == (24, 8, 1, 1)


@pytest.mark.parametrize("restriction", ["expiry", "safety", "label", "mrp"])
async def test_checkout_rechecks_lot_eligibility_instead_of_using_quote_availability(
    shop: Shop,
    restriction: str,
):
    s = shop
    quote = await s.quote()
    async with s.sessions() as db:
        lot = await db.get(Lot, s.scenario.lot)
        if restriction == "expiry":
            lot.expires_on = date.today() - timedelta(days=1)
        elif restriction == "safety":
            lot.safety_hold = True
        elif restriction == "mrp":
            lot.pack_mrp_paise = 4999
        elif restriction == "label":
            label = ProductLabelVersion(
                sku_id=s.scenario.sku,
                version=2,
                is_packaged_food=False,
                declarations={},
                created_by=s.scenario.maker,
            )
            db.add(label)
            await db.flush()
            lot.label_version_id = label.id
    assert_problem(await s.place(quote), 409, "STOCK_UNAVAILABLE")
    assert await balances(s) == (12, 0, 0, 0)


async def test_newly_verified_version_stock_cannot_fill_quote_for_held_version(shop: Shop):
    quote = await shop.quote()
    fixture = shop.scenario
    good(await fixture.lot_action("hold", shop.release_id))
    original_version, original_lot = fixture.version, fixture.lot
    async with shop.sessions() as db:
        original = await db.get(ProductVersion, original_version)
        values = {
            column.name: getattr(original, column.name)
            for column in ProductVersion.__table__.columns
            if column.name not in {"id", "version", "created_at"}
        }
        other = ProductVersion(version=2, **values)
        db.add(other)
        await db.flush()
        alternate = other.id
    try:
        fixture.version = alternate
        fixture.lot = await _another_lot(shop, release=False)
        await prepare_product(fixture)
        verified = good(await fixture.lot_action("verify"))
        good(await fixture.lot_action("release", verified["decision_id"]))
        async with shop.sessions() as db:
            lot = await db.get(Lot, fixture.lot)
            assert lot.product_version_id == alternate and lot.sellable_on_hand == 6
    finally:
        fixture.version, fixture.lot = original_version, original_lot
    assert_problem(await shop.place(quote), 409, "STOCK_UNAVAILABLE")
    assert await balances(shop) == (18, 0, 0, 0)


async def test_expiry_and_repeated_tasks_release_both_dimension_holds(shop: Shop):
    s = shop
    order = good(await s.place(await s.quote(4)), 201)
    at = datetime.fromisoformat(order["reservation_deadline"]) + timedelta(seconds=1)
    assert sorted(await gather(s.sweep(at), s.sweep(at))) == [0, 1]
    assert await balances(s) == (12, 0, 0, 1)
    status = good(await s.request("GET", f"/orders/{order['id']}"))
    assert status["status"] == "PAYMENT_EXPIRED"
    async with s.sessions() as db:
        assert await db.scalar(select(Reservation.state)) == "EXPIRED"
        capacity = await db.scalar(select(CapacityAllocation))
        assert capacity.state == "RELEASED" and capacity.item_units == 4
    assert await s.sweep(at + timedelta(minutes=6)) == 1
    assert good(await s.request("GET", f"/orders/{order['id']}"))["status"] == "CANCELLED"


async def test_cancellation_releases_both_holds_and_never_reopens_order(shop: Shop):
    s = shop
    quote = await s.quote(4)
    order = good(await s.place(quote), 201)
    key = uuid4()
    path = f"/orders/{order['id']}/cancel"
    body = {"expected_revision": order["revision"]}
    result = good(await s.request("POST", path, body, key=key))
    assert result["status"] == "CANCELLED"
    assert good(await s.request("POST", path, body, key=key)) == result
    assert_problem(
        await s.request("POST", path, {"expected_revision": result["revision"]}),
        409,
        "INVALID_ORDER_TRANSITION",
    )
    assert_problem(
        await s.request("POST", path, body | {"status": "CONFIRMED"}), 422, "VALIDATION_ERROR"
    )
    assert_problem(await s.place(quote), 409, "QUOTE_ALREADY_ACCEPTED")
    assert await s.sweep(datetime.now(UTC) + timedelta(days=1)) == 0
    assert await balances(s) == (12, 0, 0, 1)


async def test_existing_hold_expiry_can_race_new_checkout_without_losing_new_hold(shop: Shop):
    s = shop
    older = good(await s.place(await s.quote(6)), 201)
    new_quote = await s.quote(6, customer=1)
    expired_at = datetime.fromisoformat(older["reservation_deadline"]) + timedelta(seconds=1)

    async def expire_existing():
        async with s.sessions() as db:
            return await maintain_order(
                db, UUID(older["id"]), s.scenario.store, expired_at, uuid4()
            )

    second, expired = await gather(s.place(new_quote, 1), expire_existing())
    assert expired
    newer = good(second, 201)
    assert await balances(s) == (12, 6, 1, 2)
    assert good(await s.request("GET", f"/orders/{older['id']}"))["status"] == "PAYMENT_EXPIRED"
    assert (
        good(await s.request("GET", f"/orders/{newer['id']}", customer=1))["status"]
        == "PENDING_PAYMENT"
    )


@pytest.mark.parametrize("replacement", [False, True])
async def test_quarantine_reallocates_or_cancels_unfulfillable_order(shop: Shop, replacement: bool):
    s = shop
    order = good(await s.place(await s.quote(3)), 201)
    eligible = await _another_lot(s, expiry_days=10) if replacement else None
    response = await s.scenario.lot_action("hold", s.release_id)
    assert_problem(response, 409, "STOCK_RECONCILIATION_REQUIRED")
    assert await s.sweep() == 1
    detail = good(await s.request("GET", f"/orders/{order['id']}"))
    assert detail["status"] == ("PENDING_PAYMENT" if replacement else "CANCELLED")
    async with s.sessions() as db:
        blocked = await db.get(Lot, s.scenario.lot)
        assert blocked.safety_hold and blocked.reserved == 0
        still_held = (
            await db.scalars(
                select(ReservationAllocation).where(
                    ReservationAllocation.released < ReservationAllocation.allocated,
                )
            )
        ).all()
        assert [row.lot_id for row in still_held] == ([eligible] if replacement else [])
        assert await db.scalar(select(func.count()).select_from(OrderException)) >= 1
    assert await s.sweep() == 0


async def test_concurrent_checkout_and_quarantine_leave_no_unsafe_live_allocation(shop: Shop):
    s = shop
    quote = await s.quote(2)
    placement, hold = await gather(s.place(quote), s.scenario.lot_action("hold", s.release_id))
    assert placement.status_code in (201, 409) and hold.status_code in (200, 409)
    await s.sweep()
    assert (await balances(s))[1:3] == (0, 0)


async def test_confirmed_order_has_priority_for_limited_quarantine_replacement(shop: Shop):
    s = shop
    pending = good(await s.place(await s.quote(3)), 201)
    confirmed = good(await s.place(await s.quote(3, customer=1), 1), 201)
    replacement = await _another_lot(s, qty=3)
    confirmed_id = UUID(confirmed["id"])
    async with s.sessions() as db:
        # Seed a future verified order directly. The HTTP API has no confirmation command.
        order = await db.get(Order, confirmed_id)
        order.status = "CONFIRMED"
        order.confirmed_at = datetime.now(UTC)
        reservation = await db.scalar(
            select(Reservation).where(Reservation.order_id == confirmed_id)
        )
        reservation.state = "FIRM"
        allocation = await db.scalar(
            select(CapacityAllocation).where(CapacityAllocation.order_id == confirmed_id)
        )
        allocation.state = "COMMITTED"
        window = await db.get(CapacityWindow, allocation.window_id)
        window.held_orders -= 1
        window.held_item_units -= 3
        window.committed_orders += 1
        window.committed_item_units += 3
    assert_problem(
        await s.scenario.lot_action("hold", s.release_id), 409, "STOCK_RECONCILIATION_REQUIRED"
    )
    assert await s.sweep() == 2
    assert good(await s.request("GET", f"/orders/{pending['id']}"))["status"] == "CANCELLED"
    protected = good(await s.request("GET", f"/orders/{confirmed['id']}", customer=1))
    assert protected["status"] == "CONFIRMED" and not protected["safety_blocked"]
    async with s.sessions() as db:
        reserved = await db.get(Lot, replacement)
        assert reserved.reserved == 3
        assert (await db.get(Lot, s.scenario.lot)).reserved == 0


async def test_shortage_on_confirmed_order_has_durable_block_and_exception(shop: Shop):
    order = good(await shop.place(await shop.quote(2)), 201)
    async with shop.sessions() as db:
        row = await db.get(Order, UUID(order["id"]))
        row.status = "CONFIRMED"
        row.confirmed_at = datetime.now(UTC)
        reservation = await db.scalar(select(Reservation))
        reservation.state = "FIRM"
        allocation = await db.scalar(select(CapacityAllocation))
        allocation.state = "COMMITTED"
        window = await db.get(CapacityWindow, allocation.window_id)
        window.held_orders = window.held_item_units = 0
        window.committed_orders, window.committed_item_units = 1, 2
    assert_problem(
        await shop.scenario.lot_action("hold", shop.release_id),
        409,
        "STOCK_RECONCILIATION_REQUIRED",
    )
    assert await shop.sweep() == 1
    result = good(await shop.request("GET", f"/orders/{order['id']}"))
    assert result["status"] == "CONFIRMED" and result["safety_blocked"]
    report = good(
        await shop.scenario.client.get(f"/v1/manager/stores/{shop.scenario.store}/order-exceptions")
    )
    assert {entry["code"] for entry in report["items"]} >= {
        "RESERVATION_STOCK_INELIGIBLE",
        "RESERVATION_SHORTAGE",
    }
    assert (
        next(entry for entry in report["items"] if entry["code"] == "RESERVATION_SHORTAGE")[
            "short_units"
        ]
        == 2
    )


async def test_concurrent_checkout_and_inventory_expiry_fail_closed(shop: Shop):
    s = shop
    quote = await s.quote(2)
    async with s.sessions() as db:
        (await db.get(Lot, s.scenario.lot)).expires_on = date.today() - timedelta(days=1)

    async def expire():
        async with s.sessions() as db:
            return await process_expiry(
                db, s.scenario.store, s.scenario.lot, datetime.now(UTC), "Asia/Kolkata", uuid4()
            )

    placement, processed = await gather(s.place(quote), expire())
    assert_problem(placement, 409, "STOCK_UNAVAILABLE")
    assert processed and await balances(s) == (12, 0, 0, 0)


async def _close(s: Shop, quotient: dict, *, until: datetime):
    s.scenario.actor = s.scenario.admin
    return await s.scenario.client.post(
        f"/v1/admin/stores/{s.scenario.store}/closures",
        json={
            "starts_at": quotient["window_start"],
            "ends_at": until.isoformat(),
            "expected_revision": 0,
            "reason": "Operational safety",
        },
        headers={"Idempotency-Key": str(uuid4())},
    )


async def test_concurrent_checkout_and_store_closure_cannot_keep_invalid_window(shop: Shop):
    s = shop
    quote = await s.quote(2)
    placed, closed = await gather(s.place(quote), _close(s, quote, until=s.at + timedelta(days=8)))
    good(closed, 201)
    assert placed.status_code in (201, 409)
    await s.sweep()
    assert (await balances(s))[1:3] == (0, 0)


async def test_short_store_closure_moves_held_capacity_without_repricing_or_releasing_stock(
    shop: Shop,
):
    s = shop
    quote = await s.quote(3)
    placed = good(await s.place(quote), 201)
    good(await _close(s, quote, until=datetime.fromisoformat(quote["window_end"])), 201)
    assert await s.sweep() == 1
    assert await balances(s) == (12, 3, 1, 1)
    status = good(await s.request("GET", f"/orders/{placed['id']}"))
    assert (
        status["status"] == "PENDING_PAYMENT" and status["payable_paise"] == quote["payable_paise"]
    )
    async with s.sessions() as db:
        states = (await db.scalars(select(CapacityAllocation.state))).all()
        assert sorted(states) == ["HELD", "RELEASED"]


async def test_store_closure_reconciles_pending_and_protects_confirmed_orders(
    shop: Shop, payment_secret: str
):
    confirmed, attempt, total = await hosted_payment(shop)
    good(await payment_webhook(shop, capture_notice(attempt, total), payment_secret), 202)
    quote = await shop.quote(customer=1)
    pending = good(await shop.place(quote, customer=1), 201)

    good(await _close(shop, quote, until=shop.at + timedelta(days=8)), 201)
    await shop.sweep()
    assert (
        good(await shop.request("GET", f"/orders/{pending['id']}", customer=1))["status"]
        == "CANCELLED"
    )
    current = good(await shop.request("GET", f"/orders/{confirmed['id']}"))
    assert current["status"] == "CONFIRMED"
    async with shop.sessions() as db:
        saved = await db.get(Order, UUID(confirmed["id"]))
        assert saved.safety_blocked
        exceptions = set(
            await db.scalars(select(OrderException.code).where(OrderException.order_id == saved.id))
        )
        assert "CAPACITY_WINDOW_UNAVAILABLE" in exceptions
    cancelled = good(
        await shop.request(
            "POST", f"/orders/{confirmed['id']}/cancel", {"expected_revision": current["revision"]}
        )
    )
    assert cancelled["status"] == "CANCELLED"
    assert await balances(shop) == (12, 0, 0, 2)
    async with shop.sessions() as db:
        refunded_order = await db.scalar(
            select(PaymentCapture.order_id).join(
                RefundRequest, RefundRequest.capture_id == PaymentCapture.id
            )
        )
        assert refunded_order == UUID(confirmed["id"])


async def test_reconciliation_detects_allocation_and_capacity_drift(shop: Shop):
    s = shop
    good(await s.place(await s.quote(2)), 201)
    async with s.sessions() as db:
        clean = await reconcile(db, s.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4())
        assert clean.issue_count == 0
        await db.execute(update(CapacityWindow).values(held_orders=0))
        for model in (Lot, LotBinBalance, StoreInventory):
            await db.execute(update(model).values(reserved=1))
    async with s.sessions() as db:
        finding = await reconcile(db, s.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4())
        assert {item["code"] for item in finding.findings} >= {
            "CAPACITY_ALLOCATION_MISMATCH",
            "RESERVATION_ALLOCATION_MISMATCH",
            "LEDGER_MISMATCH",
        }


async def test_migration_preserves_0011_stock_and_coverage(shop: Shop):
    s = shop

    def check(conn: Connection):
        with historical_schema(
            conn, "0011_delivery_foundation", "lots", "store_service_areas"
        ) as config:
            before = conn.scalar(
                text("SELECT physical_on_hand FROM lots WHERE id=:id"), {"id": s.scenario.lot}
            )
            command.upgrade(config, "head")
            assert (
                before
                == conn.scalar(
                    text("SELECT physical_on_hand FROM lots WHERE id=:id"), {"id": s.scenario.lot}
                )
                == 12
            )
            command.check(config)

    async with s.sessions() as db:
        await (await db.connection()).run_sync(check)


@pytest.mark.parametrize(
    "amount,rate,inclusive,interstate,expected",
    [
        (99, 1800, True, False, (84, 15, 99, 8, 7, 0)),
        (101, 1800, False, True, (101, 18, 119, 0, 0, 18)),
        (1, 5000, False, False, (1, 1, 2, 1, 0, 0)),
        (9999, 0, True, False, (9999, 0, 9999, 0, 0, 0)),
    ],
)
def test_integer_tax_rounding(amount, rate, inclusive, interstate, expected):
    result = compute_tax(
        amount,
        rate_bps=rate,
        inclusive=inclusive,
        interstate=interstate,
        central_numerator=1,
        central_denominator=2,
        profile_id=uuid4(),
        profile_revision=1,
        classification_id=uuid4(),
    )
    assert (
        result.taxable_paise,
        result.tax_paise,
        result.gross_paise,
        result.cgst_paise,
        result.sgst_paise,
        result.igst_paise,
    ) == expected

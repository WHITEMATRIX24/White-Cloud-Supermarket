from asyncio import create_task, gather
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from pydantic import SecretStr
from redis.asyncio import Redis
from sqlalchemy import func, select
from test_commerce_foundation import (
    ScopedSessions,
    Shop,
    _another_lot,
    capture_notice,
    consented_desk_quote,
    desk_post,
    good,
    hosted_payment,
    payment_webhook,
)
from test_commerce_foundation import call_desk as commerce_call_desk
from test_commerce_foundation import payment_secret as commerce_payment_secret
from test_commerce_foundation import scenario as commerce_scenario
from test_commerce_foundation import shop as commerce_shop
from test_publication import assert_problem

from app.core.config import settings
from app.main import app
from app.modules.delivery import proof, upi
from app.modules.delivery import router as delivery_router
from app.modules.delivery.models import DispatchLine
from app.modules.delivery.proof_models import DeliveryProof, DoorPayment
from app.modules.delivery.returns_models import CashSettlementItem, ReturnReceipt, ReturnReceiptItem
from app.modules.delivery_capacity.models import CapacityAllocation, CapacityWindow
from app.modules.fulfilment.models import PickScan, UnpickTask
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import RoleCode
from app.modules.identity.models import User
from app.modules.inventory.custody import lock_custody
from app.modules.inventory.exceptions import record_safety_hold
from app.modules.inventory.integrity_models import LotBinBalance
from app.modules.inventory.models import Lot, StockMovement
from app.modules.inventory.reconciliation import reconcile
from app.modules.inventory.reservation_models import ReservationAllocation
from app.modules.orders.models import OrderException
from app.modules.payments.models import RefundRequest
from app.modules.payments.providers import DynamicUpiCapture, DynamicUpiQr, LocalHostedProvider
from app.modules.payments.refunds import process_refunds

shop = commerce_shop
scenario = commerce_scenario
payment_secret = commerce_payment_secret
call_desk = commerce_call_desk


@pytest.fixture
async def picker(shop: Shop):
    async with shop.sessions() as db:
        user = User(account_type="STAFF")
        db.add(user)
        await db.flush()
        await grant_role(
            db,
            user_id=user.id,
            role=RoleCode.PICKER_PACKER,
            store_id=shop.scenario.store,
            request_id=uuid4(),
        )
        return user.id


def path(shop: Shop) -> str:
    return f"/v1/fulfilment/stores/{shop.scenario.store}/pick-tasks"


async def post(shop: Shop, route: str, body=None, *, key=None):
    return await shop.scenario.client.post(
        path(shop) + route, json=body, headers={"Idempotency-Key": str(key or uuid4())}
    )


async def order_to_pick(shop: Shop, payment_secret: str, quantity: int = 1) -> dict:
    if quantity == 1:
        order, attempt, amount = await hosted_payment(shop)
    else:
        quote = await shop.quote(quantity)
        order = good(await shop.place(quote), 201)
        attempt = good(await shop.request("POST", f"/orders/{order['id']}/payment-attempts"), 201)
        amount = quote["payable_paise"]
    good(await payment_webhook(shop, capture_notice(attempt, amount), payment_secret), 202)
    return order


async def claim_work(shop: Shop, order: dict) -> tuple[str, dict, dict]:
    queue = good(await shop.scenario.client.get(path(shop)))
    task = next(row for row in queue if row["order_id"] == order["id"])
    route = f"/{task['id']}"
    good(await post(shop, route + "/claim"))
    work = good(await shop.scenario.client.get(path(shop) + route))
    allocation = work["allocations"][0]
    body = {
        "expected_revision": work["order_revision"],
        "scan_ref": str(uuid4()),
        "allocation_id": allocation["id"],
        "sku_id": allocation["sku_id"],
        "lot_id": allocation["lot_id"],
        "bin_id": allocation["bin_id"],
        "quantity": 1,
    }
    return route, work, body


async def test_pick_scan_moves_only_reserved_custody_then_packs(
    shop: Shop, payment_secret: str, picker: UUID
):
    order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = shop.scenario.receiver
    assert_problem(await shop.scenario.client.get(path(shop)), 403, "STORE_SCOPE_DENIED")
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    for scan_field in ("sku_id", "lot_id", "bin_id"):
        assert_problem(
            await post(shop, route + "/scans", body | {scan_field: str(uuid4())}),
            409,
            "PICK_SCAN_MISMATCH",
        )
    assert_problem(
        await post(shop, route + "/scans", body | {"quantity": 2}),
        409,
        "PICK_QUANTITY_EXCEEDS_RESERVATION",
    )
    first, retry = await gather(
        post(shop, route + "/scans", body), post(shop, route + "/scans", body)
    )
    scan = good(first, 201)
    assert good(retry, 201) == scan
    async with shop.sessions() as db:
        lot = await db.get(Lot, shop.scenario.lot)
        assert (
            lot.physical_on_hand,
            lot.sellable_on_hand,
            lot.reserved,
            lot.picked_for_orders,
        ) == (12, 11, 0, 1)
        capacity = await db.scalar(select(CapacityAllocation))
        window = await db.get(CapacityWindow, capacity.window_id)
        assert (capacity.state, window.committed_orders, window.consumed_orders) == (
            "CONSUMED",
            0,
            1,
        )
        assert await db.scalar(select(func.count()).select_from(PickScan)) == 1
        movement = await db.get(StockMovement, UUID(scan["movement_id"]))
        assert (movement.kind, movement.physical_delta, movement.picked_delta) == ("PICK", 0, 1)
        report = await reconcile(
            db, shop.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4()
        )
        assert report.findings == []
        async with db.begin_nested() as savepoint:
            location = await db.get(LotBinBalance, (shop.scenario.lot, shop.scenario.bin_id))
            location.picked_for_orders -= 1
            location.sellable_on_hand += 1
            await db.flush()
            report = await reconcile(
                db, shop.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4()
            )
            assert {item["code"] for item in report.findings} >= {
                "PICK_CUSTODY_MISMATCH",
                "LOT_BIN_MISMATCH",
            }
            assert location.picked_for_orders == 0
            await savepoint.rollback()
    pack = {"expected_revision": work["order_revision"] + 1}
    assert_problem(await post(shop, route + "/pack", pack), 409, "ORDER_BAGS_NOT_SEALED")
    bag = good(await post(shop, route + "/bags", {"label_code": "WC-BAG-TEST"}), 201)
    assert_problem(
        await post(shop, route + "/bags", {"label_code": bag["label_code"]}),
        409,
        "BAG_LABEL_ALREADY_USED",
    )
    bag_route = route + f"/bags/{bag['id']}"
    assert_problem(
        await post(shop, bag_route + "/seal", {"label_code": bag["label_code"]}),
        409,
        "ORDER_BAG_EMPTY",
    )
    good(await post(shop, bag_route + "/items", {"quantity": 1, "pick_scan_id": scan["id"]}))
    assert_problem(
        await post(shop, bag_route + "/items", {"quantity": 1, "pick_scan_id": scan["id"]}),
        409,
        "BAG_QUANTITY_EXCEEDS_PICKED",
    )
    good(await post(shop, bag_route + "/seal", {"label_code": bag["label_code"]}))
    assert good(await post(shop, route + "/pack", pack))["status"] == "PACKED"


async def test_safety_held_lot_cannot_be_picked(shop: Shop, payment_secret: str, picker: UUID):
    order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = picker
    route, _, body = await claim_work(shop, order)
    async with shop.sessions() as db:
        lot = await db.get(Lot, shop.scenario.lot)
        lot.safety_hold = True
    assert_problem(await post(shop, route + "/scans", body), 409, "PICK_STOCK_INELIGIBLE")
    async with shop.sessions() as db:
        assert (await db.scalar(select(CapacityAllocation))).state == "COMMITTED"
        assert await db.scalar(select(func.count()).select_from(PickScan)) == 0


@pytest.fixture
async def rider(shop: Shop):
    async with shop.sessions() as db:
        user = User(account_type="STAFF")
        db.add(user)
        await db.flush()
        await grant_role(
            db,
            user_id=user.id,
            role=RoleCode.RIDER,
            store_id=shop.scenario.store,
            request_id=uuid4(),
        )
        return user.id


async def packed_with_rider(shop: Shop, payment_secret: str, picker: UUID, rider: UUID, order=None):
    if order is None:
        order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    return await pack_for_rider(shop, route, work, body, picker, rider)


async def pack_for_rider(shop: Shop, route: str, work: dict, body: dict, picker: UUID, rider: UUID):
    quantity = work["allocations"][0]["remaining"]
    scan = good(await post(shop, route + "/scans", body | {"quantity": quantity}), 201)
    bag = good(await post(shop, route + "/bags", {}), 201)
    bag_route = route + f"/bags/{bag['id']}"
    good(await post(shop, bag_route + "/items", {"quantity": quantity, "pick_scan_id": scan["id"]}))
    good(await post(shop, bag_route + "/seal", {"label_code": bag["label_code"]}))
    order = good(
        await post(shop, route + "/pack", {"expected_revision": work["order_revision"] + 1})
    )
    prefix = f"/v1/delivery/stores/{shop.scenario.store}/tasks"
    shop.scenario.actor = shop.scenario.checker
    task = next(
        row
        for row in good(await shop.scenario.client.get(prefix))
        if row["order_id"] == order["id"]
    )
    path = prefix + f"/{task['id']}"
    good(await delivery_post(shop, path + "/assignment", {"rider_id": str(rider)}))
    shop.scenario.actor = picker
    assert_problem(await delivery_post(shop, path + "/accept"), 403, "DELIVERY_RIDER_SCOPE_DENIED")
    shop.scenario.actor = rider
    good(await delivery_post(shop, path + "/accept"))
    return path, {"expected_revision": order["revision"]}, bag


async def delivery_post(shop: Shop, path: str, body=None, key=None):
    return await shop.scenario.client.post(
        path, json=body, headers={"Idempotency-Key": str(key or uuid4())}
    )


async def test_dispatch_requires_bag_and_only_deducts_stock_once(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    assert_problem(
        await delivery_post(shop, path + "/dispatch", body), 409, "DISPATCH_BAGS_MISSING"
    )
    good(await delivery_post(shop, path + "/bag-scans", {"label_code": bag["label_code"]}))
    key = uuid4()
    completed = good(await delivery_post(shop, path + "/dispatch", body, key))
    assert good(await delivery_post(shop, path + "/dispatch", body, key)) == completed
    assert completed["status"] == "OUT_FOR_DELIVERY"
    assert_problem(
        await delivery_post(shop, path + "/dispatch", body), 409, "DELIVERY_TASK_NOT_DISPATCHABLE"
    )
    async with shop.sessions() as db:
        lot = await db.get(Lot, shop.scenario.lot)
        assert (lot.physical_on_hand, lot.picked_for_orders) == (11, 0)
        line = await db.scalar(select(DispatchLine))
        movement = await db.get(StockMovement, line.movement_id)
        assert (movement.kind, movement.physical_delta, movement.picked_delta) == (
            "DISPATCH",
            -1,
            -1,
        )


async def test_quarantine_wins_against_dispatch_under_same_sku_lock(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    good(await delivery_post(shop, path + "/bag-scans", {"label_code": bag["label_code"]}))
    async with shop.sessions() as db:
        stock = await lock_custody(db, shop.scenario.store, shop.scenario.lot)
        await record_safety_hold(db, stock.lot, "RECALL", uuid4())
        racing = create_task(delivery_post(shop, path + "/dispatch", body))
    assert_problem(await racing, 409, "DISPATCH_STOCK_INELIGIBLE")
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(DispatchLine)) == 0
        lot = await db.get(Lot, shop.scenario.lot)
        assert (lot.physical_on_hand, lot.picked_for_orders) == (12, 1)
    await shop.sweep()
    async with shop.sessions() as db:
        unpick = await db.scalar(select(UnpickTask))
        assert unpick.reason == "SAFETY_HOLD" and unpick.quantity == 1
        scan = await db.get(PickScan, unpick.scan_id)
        allocation = await db.get(ReservationAllocation, scan.allocation_id)
        route = f"/{unpick.pick_task_id}"
        work_id = unpick.id
        returned = {
            "sku_id": str(allocation.sku_id),
            "lot_id": str(allocation.lot_id),
            "bin_id": str(allocation.bin_id),
            "quantity": 1,
            "bag_labels": [bag["label_code"]],
        }
    shop.scenario.actor = picker
    result = good(await post(shop, route + f"/unpick/{work_id}", returned))
    async with shop.sessions() as db:
        movement = await db.get(StockMovement, UUID(result["movement_id"]))
        assert (movement.kind, movement.picked_delta, movement.blocked_delta) == (
            "UNPICK_TO_BLOCKED",
            -1,
            1,
        )


@pytest.fixture
async def delivery_codes(monkeypatch):
    monkeypatch.setattr(
        settings, "delivery_otp_secret", SecretStr("delivery-proof-integration-secret-only")
    )
    codes = {}

    class Sender:
        async def send_code(self, *, phone_e164, code, message_id):
            codes[str(message_id)] = code

    app.dependency_overrides[proof.get_delivery_otp_sender] = Sender
    try:
        async with Redis.from_url(settings.redis_url) as redis:
            monkeypatch.setattr(delivery_router, "login_redis", redis)
            yield codes
    finally:
        app.dependency_overrides.pop(proof.get_delivery_otp_sender)


async def door_order(shop: Shop, monkeypatch) -> tuple[dict, int]:
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [shop.scenario.store])
    path, body = await consented_desk_quote(shop)
    order = good(await desk_post(shop, path + "/orders", body | {"mode": "PAY_AT_DOOR"}), 201)
    return order, body["payable_paise"]


async def dispatch_bag(shop: Shop, path: str, body: dict, bag: dict) -> dict:
    good(await delivery_post(shop, path + "/bag-scans", {"label_code": bag["label_code"]}))
    return good(await delivery_post(shop, path + "/dispatch", body))


@pytest.mark.parametrize("admin_receives", [False, True])
async def test_cash_and_otp_are_independent(
    admin_receives: bool,
    shop: Shop,
    call_desk,
    payment_secret: str,
    picker: UUID,
    rider: UUID,
    delivery_codes,
    monkeypatch,
):
    order, due = await door_order(shop, monkeypatch)
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider, order)
    active = await dispatch_bag(shop, path, body, bag)
    assert_problem(await delivery_post(shop, path + "/otp"), 409, "DELIVERY_PAYMENT_REQUIRED")
    assert_problem(
        await delivery_post(shop, path + "/cash-collection", {"amount_paise": due - 1}),
        409,
        "DELIVERY_COLLECTION_AMOUNT_MISMATCH",
    )
    key = uuid4()
    cash = good(
        await delivery_post(shop, path + "/cash-collection", {"amount_paise": due}, key), 201
    )
    assert (
        good(await delivery_post(shop, path + "/cash-collection", {"amount_paise": due}, key), 201)
        == cash
    )
    assert_problem(
        await delivery_post(shop, path + "/cash-collection", {"amount_paise": due}),
        409,
        "DELIVERY_COLLECTION_NOT_DUE",
    )
    challenge = good(await delivery_post(shop, path + "/otp"), 202)
    assert set(challenge) == {"challenge_id", "expires_at"}
    code = delivery_codes[challenge["challenge_id"]]
    wrong = "000000" if code != "000000" else "111111"
    for submitted, expected in ((wrong, False), (code, True)):
        response = await delivery_post(
            shop,
            path + "/delivery-proof",
            {"challenge_id": challenge["challenge_id"], "code": submitted},
        )
        if expected:
            assert good(response)["status"] == "DELIVERED"
        else:
            assert_problem(response, 409, "DELIVERY_OTP_INVALID_OR_EXPIRED")
            assert (
                good(await shop.request("GET", f"/orders/{active['id']}"))["status"]
                == "OUT_FOR_DELIVERY"
            )
    assert_problem(
        await delivery_post(
            shop,
            path + "/delivery-proof",
            {"challenge_id": challenge["challenge_id"], "code": code},
        ),
        409,
        "DELIVERY_NOT_IN_PROGRESS",
    )
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(DoorPayment)) == 1
        assert await db.scalar(select(func.count()).select_from(DeliveryProof)) == 1
        assert await db.scalar(select(OrderException.code)) == "PAYMENT_COLLECTED_PROOF_FAILED"
    shop.scenario.actor = shop.scenario.checker
    paid_view = good(
        await shop.scenario.client.get(
            f"/v1/manager/stores/{shop.scenario.store}/orders/{active['id']}/payment"
        )
    )
    assert paid_view["door_payment"]["method"] == "CASH"
    assert paid_view["door_payment"]["amount_paise"] == due
    assert paid_view["door_payment"]["provider_reference"] is None
    if admin_receives:
        shop.scenario.actor = shop.scenario.admin
    settlement_path = f"/v1/manager/stores/{shop.scenario.store}/cash-settlements"
    payload = {"rider_id": str(rider), "order_ids": [active["id"]], "received_paise": due - 100}
    results = await gather(
        delivery_post(shop, settlement_path, payload), delivery_post(shop, settlement_path, payload)
    )
    created, rejected = sorted(results, key=lambda response: response.status_code)
    settlement = good(created, 201)
    assert (settlement["state"], settlement["variance_paise"]) == ("VARIANCE", -100)
    assert_problem(rejected, 409, "CASH_COLLECTION_ALREADY_SETTLED")
    review = settlement_path + f"/{settlement['id']}/variance-review"
    review_body = {"reason": "Count discrepancy reviewed"}
    if not admin_receives:
        assert_problem(
            await delivery_post(shop, review, review_body),
            403,
            "CASH_VARIANCE_REQUIRES_SEPARATE_REVIEWER",
        )
        shop.scenario.actor = shop.scenario.maker
    key = uuid4()
    reviewed = good(await delivery_post(shop, review, review_body, key))
    assert good(await delivery_post(shop, review, review_body, key)) == reviewed
    assert (reviewed["state"], reviewed["variance_paise"]) == ("VARIANCE_RESOLVED", -100)
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CashSettlementItem)) == 1
        assert (await db.get(DoorPayment, UUID(active["id"]))).amount_paise == due
        report = await reconcile(
            db, shop.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4()
        )
        assert report.findings == []


async def test_reattempt_preserves_first_dispatch_custody(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    await dispatch_bag(shop, path, body, bag)
    failed = good(await delivery_post(shop, path + "/failure", {"reason": "CUSTOMER_UNAVAILABLE"}))
    assert failed["status"] == "DELIVERY_FAILED"
    shop.scenario.actor = shop.scenario.checker
    reattempt = good(
        await delivery_post(
            shop, path + "/reattempt", {"rider_id": str(rider), "reason": "CUSTOMER_RESCHEDULED"}
        )
    )
    shop.scenario.actor = rider
    assert good(await delivery_post(shop, path + "/accept"))["number"] == 2
    assert (await dispatch_bag(shop, path, {"expected_revision": reattempt["revision"]}, bag))[
        "status"
    ] == "OUT_FOR_DELIVERY"
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(DispatchLine)) == 1
        lot = await db.get(Lot, shop.scenario.lot)
        assert (lot.physical_on_hand, lot.picked_for_orders) == (11, 0)


async def test_upi_uses_a_verified_provider_observation(
    shop: Shop, call_desk, payment_secret: str, picker: UUID, rider: UUID, monkeypatch
):
    order, due = await door_order(shop, monkeypatch)
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider, order)
    await dispatch_bag(shop, path, body, bag)

    class Provider:
        amount = 0

        async def create_fixed_qr(self, collection_reference, amount_paise, expires_at):
            assert amount_paise == due
            return DynamicUpiQr("qr_test", "https://example.invalid/qr", expires_at)

        async def lookup_qr_capture(self, qr_id):
            if not self.amount:
                return None
            return DynamicUpiCapture(
                qr_id=qr_id, payment_id="pay_door_fixture", amount_paise=self.amount, currency="INR"
            )

    provider = Provider()
    app.dependency_overrides[upi.get_dynamic_upi_provider] = lambda: provider
    try:
        session = good(await delivery_post(shop, path + "/upi"), 201)
        verify = path + f"/upi/{session['id']}/verify"
        assert_problem(await delivery_post(shop, verify), 409, "DELIVERY_UPI_PAYMENT_PENDING")
        assert_problem(
            await delivery_post(shop, path + "/cash-collection", {"amount_paise": due}),
            409,
            "DELIVERY_UPI_RECONCILIATION_REQUIRED",
        )
        provider.amount = due - 1
        assert_problem(await delivery_post(shop, verify), 409, "DELIVERY_UPI_CAPTURE_MISMATCH")
        provider.amount = due
        result = good(await delivery_post(shop, verify))
        assert result["method"] == "UPI" and result["amount_paise"] == due
        assert good(await delivery_post(shop, verify)) == result
        shop.scenario.actor = shop.scenario.checker
        order_view = good(
            await shop.scenario.client.get(
                f"/v1/manager/stores/{shop.scenario.store}/orders/{order['id']}"
            )
        )
        assert order_view["channel"] == "PHONE"
        upi_view = good(
            await shop.scenario.client.get(
                f"/v1/manager/stores/{shop.scenario.store}/orders/{order['id']}/payment"
            )
        )
        assert upi_view["door_payment"]["method"] == "UPI"
        assert upi_view["door_payment"]["amount_paise"] == due
        assert upi_view["door_payment"]["provider_reference"] == "pay_door_fixture"
    finally:
        app.dependency_overrides.pop(upi.get_dynamic_upi_provider)


async def test_return_receipt_is_idempotent_and_blocked(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    active = await dispatch_bag(shop, path, body, bag)
    good(await delivery_post(shop, path + "/failure", {"reason": "DELIVERY_REFUSED"}))
    async with shop.sessions() as db:
        scan = await db.scalar(select(PickScan))
        allocation = await db.get(ReservationAllocation, scan.allocation_id)
        line = {
            "pick_scan_id": str(scan.id),
            "sku_id": str(allocation.sku_id),
            "lot_id": str(allocation.lot_id),
            "received": 1,
        }
    shop.scenario.actor = shop.scenario.checker
    payload = {
        "label_code": bag["label_code"],
        "return_bin_id": str(shop.scenario.bin_id),
        "lines": [line],
    }
    key = uuid4()
    first, repeated = await gather(
        delivery_post(shop, path + "/returns", payload, key),
        delivery_post(shop, path + "/returns", payload, key),
    )
    receipt = good(first, 201)
    assert good(repeated, 201) == receipt
    assert good(await shop.request("GET", f"/orders/{active['id']}"))["status"] == "RETURN_RECEIVED"
    async with shop.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(ReturnReceipt)) == 1
        lot = await db.get(Lot, shop.scenario.lot)
        assert (lot.physical_on_hand, lot.sellable_on_hand, lot.blocked_on_hand) == (12, 11, 1)
        returned = await db.scalar(select(ReturnReceiptItem))
        movement = await db.get(StockMovement, returned.movement_id)
        assert (returned.received, movement.physical_delta, movement.blocked_delta) == (1, 1, 1)
        report = await reconcile(
            db, shop.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4()
        )
        assert report.findings == []
    disposition = path + f"/returns/{receipt['id']}/items/{line['pick_scan_id']}/disposition"
    assert_problem(
        await delivery_post(shop, disposition, {"decision": "SELLABLE", "reason": "Seal damaged"}),
        409,
        "RETURN_PACKAGING_REVIEW_REQUIRED",
    )
    blocked = good(
        await delivery_post(
            shop, disposition, {"decision": "KEEP_BLOCKED", "reason": "Seal damaged"}
        )
    )
    assert blocked["decision"] == "KEEP_BLOCKED"
    closure = {"support_reviewed": True, "reason": "Reviewed returned stock and support outcome"}
    assert_problem(
        await delivery_post(shop, path + "/returns/close", closure),
        409,
        "RETURN_REFUND_SETTLEMENT_REQUIRED",
    )
    payment = good(await shop.request("GET", f"/orders/{active['id']}/payment"))
    capture = payment["captures"][0]
    case = good(
        await shop.request(
            "POST",
            f"/orders/{active['id']}/support-cases",
            {"category": "PAYMENT", "message": "Please refund my returned order"},
        ),
        201,
    )
    support = f"/v1/manager/stores/{shop.scenario.store}/support-cases/{case['id']}"
    reviewed = good(
        await delivery_post(
            shop,
            support + "/state",
            {
                "expected_revision": case["revision"],
                "state": "UNDER_REVIEW",
                "reason": "Verified failed delivery return",
            },
        )
    )
    shop.scenario.actor = shop.scenario.admin
    good(
        await delivery_post(
            shop,
            support + "/refund",
            {
                "expected_revision": reviewed["revision"],
                "amount_paise": capture["amount_paise"],
                "reason": "Approved full refund for returned order",
            },
        ),
        201,
    )
    assert (
        await process_refunds(ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret))
        == 1
    )
    assert (
        good(
            await delivery_post(
                shop,
                support + "/state",
                {
                    "expected_revision": reviewed["revision"] + 1,
                    "state": "RESOLVED",
                    "reason": "Confirmed reversal for returned order",
                },
            )
        )["state"]
        == "RESOLVED"
    )
    assert (
        good(await delivery_post(shop, path + "/returns/close", closure))["status"]
        == "CLOSED_FAILED"
    )


async def test_zero_fulfilable_shortage_releases_capacity_and_refunds(
    shop: Shop, payment_secret: str, picker: UUID
):
    order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    report = good(await post(shop, route + "/short-picks", body | {"reason": "MISSING"}), 201)
    assert (report["state"], report["still_unallocated"]) == ("UNRESOLVED", 1)
    shop.scenario.actor = shop.scenario.checker
    outcome = good(
        await post(
            shop,
            route + f"/short-picks/{report['id']}/cancel",
            {"expected_revision": work["order_revision"] + 1},
        )
    )
    assert outcome["status"] == "CANCELLED"
    async with shop.sessions() as db:
        window = await db.scalar(select(CapacityWindow))
        assert (window.committed_orders, window.consumed_orders) == (0, 0)
        assert (await db.scalar(select(RefundRequest))).reason == "ORDER_CANCELLED"
        lot = await db.get(Lot, shop.scenario.lot)
        assert (lot.physical_on_hand, lot.reserved, lot.safety_hold) == (12, 0, True)


async def test_cancellation_requires_physical_unpick_before_refund(
    shop: Shop, payment_secret: str, picker: UUID
):
    order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    good(await post(shop, route + "/scans", body), 201)
    result = good(
        await shop.request(
            "POST",
            f"/orders/{order['id']}/cancel",
            {"expected_revision": work["order_revision"] + 1},
        )
    )
    assert result["status"] == "CANCEL_REQUESTED"
    work_row = good(await shop.scenario.client.get(path(shop) + route + "/unpick"))[0]
    shop.scenario.actor = shop.scenario.checker
    finish = {"expected_revision": result["revision"]}
    assert_problem(await post(shop, route + "/cancellation", finish), 409, "UNPICK_REQUIRED")
    shop.scenario.actor = picker
    result = good(
        await post(
            shop,
            route + f"/unpick/{work_row['id']}",
            {field: body[field] for field in ("sku_id", "lot_id", "bin_id", "quantity")},
        )
    )
    async with shop.sessions() as db:
        movement = await db.get(StockMovement, UUID(result["movement_id"]))
        assert (movement.kind, movement.physical_delta, movement.picked_delta) == (
            "UNPICK_TO_SELLABLE",
            0,
            -1,
        )
    shop.scenario.actor = shop.scenario.checker
    assert good(await post(shop, route + "/cancellation", finish))["status"] == "CANCELLED"
    async with shop.sessions() as db:
        assert (await db.scalar(select(CapacityAllocation))).state == "CONSUMED"
        assert (await db.scalar(select(RefundRequest))).state == "REQUESTED"


async def test_cancel_and_pick_use_the_same_order_revision(
    shop: Shop, payment_secret: str, picker: UUID
):
    order = await order_to_pick(shop, payment_secret)
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    pick, cancel = await gather(
        post(shop, route + "/scans", body),
        shop.request(
            "POST",
            f"/orders/{order['id']}/cancel",
            {"expected_revision": work["order_revision"]},
        ),
    )
    assert (pick.status_code, cancel.status_code) in ((201, 409), (409, 200))
    saved_order = good(await shop.request("GET", f"/orders/{order['id']}"))
    async with shop.sessions() as db:
        lot = await db.get(Lot, shop.scenario.lot)
        scans = await db.scalar(select(func.count()).select_from(PickScan))
        refunds = await db.scalar(select(func.count()).select_from(RefundRequest))
        if pick.status_code == 201:
            assert (saved_order["status"], lot.picked_for_orders, scans, refunds) == (
                "PICKING",
                1,
                1,
                0,
            )
        else:
            assert (saved_order["status"], lot.picked_for_orders, scans, refunds) == (
                "CANCELLED",
                0,
                0,
                1,
            )


@pytest.mark.parametrize("quantity", [1, 13])
async def test_short_pick_reallocation_or_exact_partial_refund(
    shop: Shop, payment_secret: str, picker: UUID, quantity: int
):
    earlier = await _another_lot(shop, qty=1)
    order = await order_to_pick(shop, payment_secret, quantity)
    shop.scenario.actor = picker
    route, work, initial = await claim_work(shop, order)
    allocation = next(row for row in work["allocations"] if row["lot_id"] == str(earlier))
    report = good(
        await post(
            shop,
            route + "/short-picks",
            initial
            | {
                "allocation_id": allocation["id"],
                "lot_id": allocation["lot_id"],
                "bin_id": allocation["bin_id"],
                "reason": "MISSING",
            },
        ),
        201,
    )
    if quantity == 1:
        assert report["state"] == "REALLOCATED"
    else:
        assert report["state"] == "UNRESOLVED"
        shop.scenario.actor = shop.scenario.checker
        cancelled = good(
            await post(
                shop,
                route + f"/short-picks/{report['id']}/cancel",
                {"expected_revision": work["order_revision"] + 1},
            )
        )
        assert cancelled["status"] == "CONFIRMED"
        async with shop.sessions() as db:
            refund = await db.scalar(select(RefundRequest))
            assert refund.reason == "SHORTAGE" and refund.amount_paise == 4500
        shop.scenario.actor = picker
    refreshed = good(await shop.scenario.client.get(path(shop) + route))
    expected = 1 if quantity == 1 else 12
    assert [(row["lot_id"], row["remaining"]) for row in refreshed["allocations"]] == [
        (str(shop.scenario.lot), expected)
    ]


async def test_delivery_otp_expiry_is_enforced(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, delivery_codes, monkeypatch
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    await dispatch_bag(shop, path, body, bag)
    challenge = good(await delivery_post(shop, path + "/otp"), 202)
    later = datetime.now(UTC) + timedelta(minutes=6)

    class Clock(datetime):
        @classmethod
        def now(cls, tz=None):
            return later

    monkeypatch.setattr(proof, "datetime", Clock)
    assert_problem(
        await delivery_post(
            shop,
            path + "/delivery-proof",
            {
                "challenge_id": challenge["challenge_id"],
                "code": delivery_codes[challenge["challenge_id"]],
            },
        ),
        409,
        "DELIVERY_OTP_INVALID_OR_EXPIRED",
    )

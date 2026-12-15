from datetime import UTC, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.audit.service import record_event
from app.modules.catalogue.models import ProductLabelVersion, ProductVersion
from app.modules.customer_support.models import OfflineRefund, SupportCase
from app.modules.delivery.dispatch import locked_delivery
from app.modules.delivery.models import DispatchLine
from app.modules.delivery.proof_models import DoorPayment
from app.modules.delivery.returns_models import ReturnDisposition, ReturnReceipt, ReturnReceiptItem
from app.modules.fulfilment.models import BagItem, OrderBag, PickScan, PickTask
from app.modules.inventory.custody import BUCKET_FIELDS, lock_custody, record_movement
from app.modules.inventory.integrity_models import LotBinBalance
from app.modules.inventory.models import Bin, Lot
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import lock_reservation_skus, unsafe_stock
from app.modules.orders.carts import Body
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import _exception
from app.modules.payments.models import PaymentCapture, RefundRequest


class ReturnLine(Body):
    pick_scan_id: UUID
    sku_id: UUID
    lot_id: UUID
    received: int = Field(strict=True, ge=0, le=99)


class ReturnInput(Body):
    label_code: str = Field(pattern=r"^[A-Z0-9-]{6,48}$")
    return_bin_id: UUID
    lines: list[ReturnLine] = Field(min_length=1, max_length=4950)


class ReceiptView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    task_id: UUID
    bag_id: UUID
    bin_id: UUID
    received_at: datetime


class ReturnExpectedLine(BaseModel):
    pick_scan_id: UUID
    sku_id: UUID
    lot_id: UUID
    expected: int
    product_name: str | None = None
    batch_no: str | None = None


class ReturnBagWork(BaseModel):
    task_id: UUID
    label_code: str
    lines: list[ReturnExpectedLine]


class ReturnReviewLine(BaseModel):
    receipt_id: UUID
    label_code: str
    pick_scan_id: UUID
    expected: int
    received: int
    decision: str | None


async def return_review(
    db: AsyncSession,
    store_id: UUID,
    task_id: UUID,
) -> list[ReturnReviewLine]:
    task, _ = await locked_delivery(db, store_id, task_id)
    rows = await db.execute(
        select(ReturnReceiptItem, OrderBag.label_code, ReturnDisposition.decision)
        .join(ReturnReceipt, ReturnReceipt.id == ReturnReceiptItem.receipt_id)
        .join(OrderBag, OrderBag.id == ReturnReceipt.bag_id)
        .outerjoin(
            ReturnDisposition,
            (ReturnDisposition.receipt_id == ReturnReceiptItem.receipt_id)
            & (ReturnDisposition.pick_scan_id == ReturnReceiptItem.pick_scan_id),
        )
        .where(ReturnReceipt.task_id == task.id)
        .order_by(ReturnReceipt.received_at, ReturnReceipt.id, ReturnReceiptItem.pick_scan_id)
    )
    return [
        ReturnReviewLine(
            receipt_id=item.receipt_id,
            label_code=label,
            pick_scan_id=item.pick_scan_id,
            expected=item.expected,
            received=item.received,
            decision=decision,
        )
        for item, label, decision in rows
    ]


def _expected_lines(bag_id: UUID):
    return (
        select(BagItem, ReservationAllocation)
        .join(PickScan, PickScan.id == BagItem.pick_scan_id)
        .join(DispatchLine, DispatchLine.pick_scan_id == PickScan.id)
        .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
        .where(BagItem.bag_id == bag_id)
        .order_by(ReservationAllocation.sku_id, ReservationAllocation.lot_id, BagItem.pick_scan_id)
    )


async def return_bag_work(db: AsyncSession, store: UUID, label: str) -> ReturnBagWork:
    from app.modules.delivery.models import DeliveryTask
    from app.modules.orders.models import Order

    result = (
        await db.execute(
            select(OrderBag.id, DeliveryTask.id)
            .join(PickTask, PickTask.id == OrderBag.task_id)
            .join(DeliveryTask, DeliveryTask.order_id == PickTask.order_id)
            .join(Order, Order.id == DeliveryTask.order_id)
            .outerjoin(ReturnReceipt, ReturnReceipt.bag_id == OrderBag.id)
            .where(
                DeliveryTask.store_id == store,
                DeliveryTask.state == "DELIVERY_FAILED",
                Order.status == "DELIVERY_FAILED",
                OrderBag.label_code == label,
                OrderBag.state == "DISPATCHED",
                ReturnReceipt.id.is_(None),
            )
        )
    ).one_or_none()
    if result is None:
        raise CommandProblem(404, "RETURN_BAG_NOT_FOUND")
    bag_id, task_id = result
    rows = await db.execute(
        _expected_lines(bag_id)
        .add_columns(ProductVersion.name, Lot.batch_no)
        .join(ProductVersion, ProductVersion.id == ReservationAllocation.product_version_id)
        .join(Lot, (Lot.id == ReservationAllocation.lot_id) & (Lot.store_id == store))
    )
    return ReturnBagWork(
        task_id=task_id,
        label_code=label,
        lines=[
            ReturnExpectedLine(
                pick_scan_id=item.pick_scan_id,
                sku_id=allocation.sku_id,
                lot_id=allocation.lot_id,
                expected=item.quantity,
                product_name=name,
                batch_no=batch,
            )
            for item, allocation, name, batch in rows
        ],
    )


class DispositionInput(Body):
    decision: Literal["KEEP_BLOCKED", "SELLABLE", "MISSING_REVIEWED"]
    reason: str = Field(min_length=3, max_length=160)
    intact_packaging: bool = Field(default=False, strict=True)


class DispositionView(BaseModel):
    receipt_id: UUID
    pick_scan_id: UUID
    decision: str


class FinalReturnReview(Body):
    support_reviewed: Literal[True]
    reason: str = Field(min_length=8, max_length=160)


async def receive_bag(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: ReturnInput
) -> ReceiptView:
    task, order = await locked_delivery(db, store, task_id)
    if order.status != "DELIVERY_FAILED" or task.state != "DELIVERY_FAILED":
        raise CommandProblem(409, "DELIVERY_RETURN_NOT_AVAILABLE")
    bag = await db.scalar(
        select(OrderBag)
        .join(PickTask, PickTask.id == OrderBag.task_id)
        .where(
            PickTask.order_id == order.id,
            OrderBag.label_code == body.label_code,
            OrderBag.state == "DISPATCHED",
        )
    )
    if bag is None:
        raise CommandProblem(404, "RETURN_BAG_NOT_FOUND")
    if await db.scalar(select(ReturnReceipt.id).where(ReturnReceipt.bag_id == bag.id)):
        raise CommandProblem(409, "RETURN_BAG_ALREADY_RECEIVED")
    location = await db.scalar(
        select(Bin.id).where(Bin.id == body.return_bin_id, Bin.store_id == store, Bin.is_active)
    )
    if location is None:
        raise CommandProblem(404, "RETURN_BIN_NOT_FOUND")
    result = await db.execute(_expected_lines(bag.id))
    expected = {item.pick_scan_id: (item, allocation) for item, allocation in result}
    actual = {line.pick_scan_id: line for line in body.lines}
    if len(actual) != len(body.lines) or set(expected) != set(actual):
        raise CommandProblem(409, "RETURN_LINE_SET_MISMATCH")
    await lock_reservation_skus(db, (row.sku_id for _, row in expected.values()))
    receipt = ReturnReceipt(
        task_id=task.id, bag_id=bag.id, bin_id=location, received_by=actor, request_id=key
    )
    db.add(receipt)
    await db.flush()
    for scan_id, (item, allocation) in expected.items():
        returned = actual[scan_id]
        if (returned.sku_id, returned.lot_id) != (allocation.sku_id, allocation.lot_id):
            raise CommandProblem(409, "RETURN_LINE_SCAN_MISMATCH")
        if returned.received > item.quantity:
            raise CommandProblem(409, "RETURN_QUANTITY_EXCEEDS_DISPATCH")
        movement = None
        if returned.received:
            movement = await _receive_stock(
                db, store, location, allocation.lot_id, returned.received, actor, key
            )
        db.add(
            ReturnReceiptItem(
                receipt_id=receipt.id,
                pick_scan_id=scan_id,
                expected=item.quantity,
                received=returned.received,
                movement_id=movement,
            )
        )
        if returned.received != item.quantity:
            await _exception(
                db,
                order,
                "RETURN_QUANTITY_SHORTAGE",
                scan_id,
                key,
                short_units=item.quantity - returned.received,
            )
    bags = await db.scalar(
        select(func.count(OrderBag.id)).where(
            OrderBag.task_id == bag.task_id, OrderBag.state == "DISPATCHED"
        )
    )
    received_bags = await db.scalar(
        select(func.count(ReturnReceipt.id)).where(ReturnReceipt.task_id == task.id)
    )
    if bags == received_bags:
        order.status = "RETURN_RECEIVED"
        order.revision += 1
        order.updated_at = datetime.now(UTC)
        task.state = "CLOSED"
        append_history(db, order, "DELIVERY_FAILED", "RETURN_BAGS_RECEIVED", key, actor)
    return ReceiptView.model_validate(receipt)


async def _receive_stock(
    db: AsyncSession, store: UUID, bin_id: UUID, lot_id: UUID, quantity: int, actor: UUID, key: UUID
) -> UUID:
    stock = await lock_custody(db, store, lot_id, sku_locked=True)
    stock.validate()
    before = stock.snapshot()
    location = stock.bins.get(bin_id)
    if location is None:
        location = LotBinBalance(
            lot_id=lot_id, bin_id=bin_id, store_id=store, **dict.fromkeys(BUCKET_FIELDS, 0)
        )
        db.add(location)
        stock.bins[bin_id] = location
        await db.flush()
    stock.change(location, "physical_on_hand", quantity)
    stock.change(location, "blocked_on_hand", quantity)
    stock.classify(db, location, "RETURNED", quantity)
    return await record_movement(
        db,
        stock,
        before,
        kind="RETURN_RECEIPT",
        reason="DELIVERY_RETURN",
        request_id=key,
        operation_id=uuid4(),
        actor_id=actor,
    )


async def disposition(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    receipt_id: UUID,
    scan_id: UUID,
    actor: UUID,
    key: UUID,
    body: DispositionInput,
) -> DispositionView:
    task, order = await locked_delivery(db, store, task_id)
    receipt = await db.get(ReturnReceipt, receipt_id)
    item = await db.get(ReturnReceiptItem, (receipt_id, scan_id))
    if receipt is None or receipt.task_id != task.id or item is None:
        raise CommandProblem(404, "RETURN_RECEIPT_ITEM_NOT_FOUND")
    if await db.get(ReturnDisposition, (receipt_id, scan_id)):
        raise CommandProblem(409, "RETURN_DISPOSITION_ALREADY_RECORDED")
    if (item.received == 0) != (body.decision == "MISSING_REVIEWED"):
        raise CommandProblem(409, "RETURN_DISPOSITION_QUANTITY_MISMATCH")
    movement = None
    if body.decision == "SELLABLE":
        if not body.intact_packaging:
            raise CommandProblem(409, "RETURN_PACKAGING_REVIEW_REQUIRED")
        scan = await db.get(PickScan, scan_id)
        allocation = await db.get(ReservationAllocation, scan.allocation_id)
        line = await db.get(ReservationLine, allocation.line_id)
        await lock_reservation_skus(db, [allocation.sku_id])
        stock = await lock_custody(db, store, allocation.lot_id, sku_locked=True)
        label = await db.get(ProductLabelVersion, stock.lot.label_version_id)
        now = datetime.now(UTC)
        if (
            label is None
            or label.is_packaged_food
            or await unsafe_stock(db, store, [(line, allocation)], now, fulfil_at=now)
        ):
            raise CommandProblem(409, "RETURN_STOCK_INELIGIBLE")
        location = stock.location(receipt.bin_id)
        hold = stock.holds.get((location.bin_id, "RETURNED"))
        if hold is None or hold.quantity < item.received:
            raise CommandProblem(409, "RETURN_BLOCKED_CUSTODY_MISSING")
        before = stock.snapshot()
        stock.classify(db, location, "RETURNED", -item.received)
        stock.change(location, "blocked_on_hand", -item.received)
        stock.change(location, "sellable_on_hand", item.received)
        movement = await record_movement(
            db,
            stock,
            before,
            kind="RETURN_TO_SELLABLE",
            reason="MANAGER_RETURN_REVIEW",
            request_id=key,
            operation_id=uuid4(),
            actor_id=actor,
        )
    db.add(
        ReturnDisposition(
            receipt_id=receipt_id,
            pick_scan_id=scan_id,
            actor_id=actor,
            decision=body.decision,
            request_id=key,
            moved_id=movement,
        )
    )
    record_event(
        db,
        action="delivery.return.disposition",
        outcome="SUCCESS",
        target_type="order",
        target_id=order.id,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={"decision": body.decision, "reason": body.reason},
    )
    return DispositionView(receipt_id=receipt_id, pick_scan_id=scan_id, decision=body.decision)


async def close_return(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: FinalReturnReview
) -> OrderRef:
    task, order = await locked_delivery(db, store, task_id)
    if order.status != "RETURN_RECEIVED":
        raise CommandProblem(409, "DELIVERY_RETURN_NOT_RECEIVED")
    pending = await db.scalar(
        select(ReturnReceiptItem.pick_scan_id)
        .join(ReturnReceipt, ReturnReceipt.id == ReturnReceiptItem.receipt_id)
        .outerjoin(
            ReturnDisposition,
            (ReturnDisposition.receipt_id == ReturnReceiptItem.receipt_id)
            & (ReturnDisposition.pick_scan_id == ReturnReceiptItem.pick_scan_id),
        )
        .where(ReturnReceipt.task_id == task.id, ReturnDisposition.receipt_id.is_(None))
        .limit(1)
    )
    if pending:
        raise CommandProblem(409, "RETURN_DISPOSITION_REQUIRED")
    open_case = await db.scalar(
        select(SupportCase.id)
        .where(SupportCase.order_id == order.id, SupportCase.state.not_in(("RESOLVED", "CLOSED")))
        .limit(1)
    )
    if open_case:
        raise CommandProblem(409, "RETURN_SUPPORT_CASE_OPEN")
    door = await db.get(DoorPayment, order.id)
    if door:
        refunded = await db.scalar(
            select(func.coalesce(func.sum(OfflineRefund.amount_paise), 0)).where(
                OfflineRefund.order_id == order.id, OfflineRefund.confirmed_at.is_not(None)
            )
        )
        if refunded != door.amount_paise:
            raise CommandProblem(409, "DOOR_PAYMENT_REFUND_REVIEW_REQUIRED")
    collection = await db.get(DoorCollection, order.id)
    if collection and not door:
        collection.state = "VOIDED"
    elif not collection:
        capture = await db.scalar(
            select(PaymentCapture).where(
                PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
            )
        )
        settled = (
            await db.scalar(
                select(func.coalesce(func.sum(RefundRequest.amount_paise), 0)).where(
                    RefundRequest.capture_id == capture.id, RefundRequest.state == "SETTLED"
                )
            )
            if capture
            else 0
        )
        if capture is None or settled != capture.amount_paise:
            raise CommandProblem(409, "RETURN_REFUND_SETTLEMENT_REQUIRED")
    order.status = "CLOSED_FAILED"
    order.revision += 1
    order.updated_at = datetime.now(UTC)
    append_history(db, order, "RETURN_RECEIVED", "FAILED_DELIVERY_REVIEW_COMPLETE", key, actor)
    record_event(
        db,
        action="delivery.return.close",
        outcome="SUCCESS",
        target_type="order",
        target_id=order.id,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={"support_reviewed": True, "reason": body.reason},
    )
    return OrderRef.model_validate(order)

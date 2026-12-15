"""Manager-coordinated post-delivery returns; no fabricated custody or payments."""

from datetime import UTC, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, Field
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.modules.catalogue.models import Category, ProductLabelVersion, ProductVersion
from app.modules.customer_support import service
from app.modules.customer_support.models import CustomerReturn
from app.modules.delivery.models import DeliveryTask
from app.modules.delivery.returns import _receive_stock
from app.modules.fulfilment.models import PickScan, PickTask
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.inventory import operations
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.integrity_models import InventoryRequest
from app.modules.inventory.models import Bin, Lot
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import lock_reservation_skus, unsafe_stock
from app.modules.orders.adjustments import tax_for_quantity
from app.modules.orders.carts import Body
from app.modules.orders.lifecycle import lock_order
from app.modules.orders.models import Order, OrderItem


class SelectedReturnLine(Body):
    scan_id: UUID
    quantity: int = Field(strict=True, gt=0, le=99)


class ReturnCommand(Body):
    action: Literal["approve", "collect", "receive", "review", "cancel"]
    expected_revision: int = Field(ge=0, strict=True)
    reason: str = Field(min_length=4, max_length=240)
    confirmed: Literal[True]
    mode: Literal["PICKUP", "DROPOFF", "NO_COLLECTION"] | None = None
    rider_id: UUID | None = None
    dispositions: dict[UUID, Literal["KEEP_BLOCKED", "SELLABLE", "DISPOSAL_REQUIRED"]] = Field(
        default_factory=dict
    )
    intact_packaging: bool = False
    lines: list[SelectedReturnLine] = Field(default_factory=list, max_length=4950)
    bin_id: UUID | None = None


class ReturnPlan(BaseModel):
    state: str
    revision: int
    mode: str | None = None
    lines: list[dict]
    bins: list[dict]
    rider_id: UUID | None = None
    refund_cap_paise: int = 0
    case_state: str
    requested_items: dict[str, int] | None = None


async def source_lines(db, order):
    rows = await db.execute(
        select(PickScan, ReservationAllocation, OrderItem, Lot)
        .join(PickTask, PickTask.id == PickScan.task_id)
        .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
        .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
        .join(OrderItem, OrderItem.id == ReservationLine.order_item_id)
        .join(Lot, Lot.id == ReservationAllocation.lot_id)
        .where(
            PickTask.order_id == order.id,
            OrderItem.order_id == order.id,
            Lot.store_id == order.store_id,
            PickScan.dispatched > 0,
        )
        .order_by(OrderItem.name, Lot.batch_no, PickScan.id)
    )
    return {str(s.id): (s, a, i, lot) for s, a, i, lot in rows}


async def options(db, order, case):
    used = {}
    for r in await db.scalars(
        select(CustomerReturn).where(
            CustomerReturn.order_id == order.id, CustomerReturn.state != "CANCELLED"
        )
    ):
        for line in r.lines:
            k = line["scan_id"]
            used[k] = used.get(k, 0) + line["quantity"]
    result = []
    remaining = dict(case.requested_items or {})
    for k, (s, _a, i, lot) in (await source_lines(db, order)).items():
        if case.order_item_id and case.order_item_id != i.id:
            continue
        available = max(0, min(s.dispatched, i.fulfilled_quantity) - used.get(k, 0))
        if case.requested_items:
            available = min(available, remaining.get(str(i.sku_id), 0))
            remaining[str(i.sku_id)] = remaining.get(str(i.sku_id), 0) - available
        if available:
            result.append(
                dict(
                    scan_id=k,
                    sku_id=str(i.sku_id),
                    name=i.name,
                    batch=lot.batch_no,
                    quantity=available,
                    unit_paise=min(i.unit_price_paise, i.gross_paise // i.quantity),
                )
            )
    return result


async def plan(db, case, order):
    r = await db.get(CustomerReturn, case.id)
    bins = [
        dict(id=str(b.id), code=b.code)
        for b in await db.scalars(
            select(Bin).where(Bin.store_id == order.store_id, Bin.is_active).order_by(Bin.code)
        )
    ]
    rider = await db.scalar(select(DeliveryTask.rider_id).where(DeliveryTask.order_id == order.id))
    lines = []
    if r:
        for line in r.lines:
            entry = dict(line)
            if entry.get("disposal_request_id"):
                request = await db.get(InventoryRequest, UUID(entry["disposal_request_id"]))
                entry["disposal_state"] = request.state if request else "REVIEW"
            lines.append(entry)
    return ReturnPlan(
        state=r.state if r else "NOT_STARTED",
        revision=r.revision if r else 0,
        mode=r.mode if r else None,
        lines=lines if r else await options(db, order, case),
        bins=bins,
        rider_id=r.rider_id if r else rider,
        refund_cap_paise=r.refund_cap_paise if r else 0,
        case_state=case.state,
        requested_items=case.requested_items,
    )


async def get_plan(db, store, cid):
    case = await service.scoped_case(db, cid, store=store)
    order = await db.get(Order, case.order_id)
    if order.status != "DELIVERED" or case.category != "RETURN":
        raise CommandProblem(409, "CUSTOMER_RETURN_NOT_AVAILABLE")
    return await plan(db, case, order)


async def command(db, store, cid, actor, key, body, *, admin=False, worker=None):
    case = await service.scoped_case(db, cid, store=store)
    order = await lock_order(db, case.order_id, store)
    case = await service.scoped_case(db, cid, store=store, lock=True)
    if (
        order.status != "DELIVERED"
        or case.category != "RETURN"
        or case.state not in ("OPEN", "UNDER_REVIEW", "WAITING_CUSTOMER")
    ):
        raise CommandProblem(409, "CUSTOMER_RETURN_NOT_AVAILABLE")
    if worker is None and body.action in ("collect", "receive"):
        raise CommandProblem(403, "RETURN_STAFF_ACTION_REQUIRED")
    if worker is None and case.handler_id not in (None, actor) and not admin:
        raise CommandProblem(403, "SUPPORT_HANDLER_SCOPE_DENIED")
    r = await db.get(CustomerReturn, cid, with_for_update=True)
    if body.expected_revision != (r.revision if r else 0):
        raise CommandProblem(409, "RETURN_REVISION_CONFLICT")
    if worker == "rider" and (not r or r.rider_id != actor or body.action != "collect"):
        raise CommandProblem(403, "RETURN_ASSIGNEE_SCOPE_DENIED")
    if worker == "receiver" and (not r or body.action != "receive"):
        raise CommandProblem(403, "RETURN_RECEIVER_SCOPE_DENIED")
    previous = case.state
    if body.action == "approve":
        if r or not body.mode or not body.lines:
            raise CommandProblem(409, "RETURN_APPROVAL_INVALID")
        available = {x["scan_id"]: x for x in await options(db, order, case)}
        selected = {}
        for line in body.lines:
            k = str(line.scan_id)
            if k in selected or k not in available or line.quantity > available[k]["quantity"]:
                raise CommandProblem(409, "RETURN_QUANTITY_EXCEEDS_DELIVERED")
            selected[k] = dict(available[k], quantity=line.quantity)
        rider = await db.scalar(
            select(DeliveryTask.rider_id).where(DeliveryTask.order_id == order.id)
        )
        rider = body.rider_id or rider
        if body.mode == "NO_COLLECTION" and not admin:
            raise CommandProblem(403, "RETURN_EXCEPTION_REQUIRES_SUPER_ADMIN")
        if body.mode == "PICKUP" and (
            not rider
            or not await has_permission(
                db,
                ActorContext(rider),
                PermissionCode.DELIVERY_COMPLETE,
                store_id=store,
                resource_user_id=rider,
            )
        ):
            raise CommandProblem(409, "RIDER_NOT_ELIGIBLE")
        sources = await source_lines(db, order)
        quantities = {}
        for k, entry in selected.items():
            item = sources[k][2]
            quantities[item.id] = quantities.get(item.id, 0) + entry["quantity"]
        cap = 0
        for item_id, qty in quantities.items():
            cap += tax_for_quantity(order, await db.get(OrderItem, item_id), qty).gross_paise
        r = CustomerReturn(
            case_id=cid,
            order_id=order.id,
            state="REVIEWED" if body.mode == "NO_COLLECTION" else "APPROVED",
            mode=body.mode,
            revision=1,
            lines=list(selected.values()),
            refund_cap_paise=cap,
            rider_id=rider if body.mode == "PICKUP" else None,
            approved_by=actor,
        )
        db.add(r)
        case.state = "UNDER_REVIEW"
    elif not r:
        raise CommandProblem(409, "RETURN_NOT_STARTED")
    else:
        if body.action == "collect" and r.state == "APPROVED" and r.mode == "PICKUP":
            actual = {str(line.scan_id): line.quantity for line in body.lines}
            if len(actual) != len(body.lines) or actual != {
                x["scan_id"]: x["quantity"] for x in r.lines
            }:
                raise CommandProblem(409, "RETURN_PICKUP_MISMATCH")
            r.state = "COLLECTED"
        elif body.action == "receive" and (
            r.state == "COLLECTED" or (r.mode == "DROPOFF" and r.state == "APPROVED")
        ):
            if not body.bin_id or not await db.scalar(
                select(Bin.id).where(Bin.id == body.bin_id, Bin.store_id == store, Bin.is_active)
            ):
                raise CommandProblem(404, "RETURN_BIN_NOT_FOUND")
            actual = {str(line.scan_id): line.quantity for line in body.lines}
            if len(actual) != len(body.lines) or actual != {
                x["scan_id"]: x["quantity"] for x in r.lines
            }:
                raise CommandProblem(409, "RETURN_RECEIPT_MISMATCH")
            sources = await source_lines(db, order)
            if not all(k in sources for k in actual):
                raise CommandProblem(409, "RETURN_STOCK_RECONCILIATION_REQUIRED")
            await lock_reservation_skus(db, [sources[k][1].sku_id for k in actual])
            for k, qty in actual.items():
                await _receive_stock(db, store, body.bin_id, sources[k][1].lot_id, qty, actor, key)
            r.received_bin_id = body.bin_id
            r.received_by = actor
            r.state = "RECEIVED"
        elif body.action == "review" and r.state == "RECEIVED":
            if not body.dispositions or set(map(str, body.dispositions)) != {
                x["scan_id"] for x in r.lines
            }:
                raise CommandProblem(409, "RETURN_DISPOSITION_REQUIRED")
            sources = await source_lines(db, order)
            await lock_reservation_skus(db, [sources[x["scan_id"]][1].sku_id for x in r.lines])
            revised = []
            for entry in r.lines:
                decision = body.dispositions[UUID(entry["scan_id"])]
                _, allocation, _, _ = sources[entry["scan_id"]]
                stock = await lock_custody(db, store, allocation.lot_id, sku_locked=True)
                stock.validate()
                location = stock.location(r.received_bin_id)
                hold = stock.holds.get((location.bin_id, "RETURNED"))
                if hold is None or hold.quantity < entry["quantity"]:
                    raise CommandProblem(409, "RETURN_BLOCKED_CUSTODY_MISSING")
                if decision == "SELLABLE":
                    label = await db.get(ProductLabelVersion, stock.lot.label_version_id)
                    version = await db.get(ProductVersion, stock.lot.product_version_id)
                    category = (
                        await db.get(Category, version.category_id)
                        if version and version.category_id
                        else None
                    )
                    line = await db.get(ReservationLine, allocation.line_id)
                    now = datetime.now(UTC)
                    if (
                        not body.intact_packaging
                        or not label
                        or label.is_packaged_food
                        or not category
                        or category.code
                        not in {"CAT_ADHESIVES", "CAT_HOME", "CAT_PERSONAL", "CAT_STATIONERY"}
                        or await unsafe_stock(db, store, [(line, allocation)], now, fulfil_at=now)
                    ):
                        raise CommandProblem(409, "RETURN_STOCK_INELIGIBLE")
                    before = stock.snapshot()
                    qty = entry["quantity"]
                    stock.classify(db, location, "RETURNED", -qty)
                    stock.change(location, "blocked_on_hand", -qty)
                    stock.change(location, "sellable_on_hand", qty)
                    await record_movement(
                        db,
                        stock,
                        before,
                        kind="RETURN_TO_SELLABLE",
                        reason="MANAGER_RETURN_REVIEW",
                        request_id=key,
                        operation_id=uuid4(),
                        actor_id=actor,
                    )
                revised.append(dict(entry, disposition=decision))
            r.lines = revised
            r.state = "REVIEWED"
        elif body.action == "cancel" and r.state == "APPROVED":
            r.state = "CANCELLED"
        else:
            raise CommandProblem(409, "RETURN_TRANSITION_NOT_ALLOWED")
        r.revision += 1
    if worker is None:
        case.handler_id = actor
    case.revision += 1
    # Existing public conversation records status without exposing internal identifiers.
    service._record(db, case, order, previous, actor, key, "CUSTOMER_RETURN_" + r.state)
    from app.modules.audit.service import record_event

    record_event(
        db,
        action="support.return." + body.action,
        outcome="SUCCESS",
        target_type="support_case",
        target_id=cid,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={"reason": body.reason},
    )
    await db.flush()
    return await plan(db, case, order)


WorkerRole = Literal["rider", "receiver"]


class StaffReturn(BaseModel):
    case_id: UUID
    reference: str
    address: str | None = None
    plan: ReturnPlan


def pickup_address(order):
    return ", ".join(
        str(order.address_snapshot.get(k))
        for k in ("recipient_name", "building", "street", "locality", "city", "postal_code")
        if order.address_snapshot.get(k)
    )


async def request_linked_disposal(db, store, cid, scan_id, actor, key, evidence_id, reason):
    case = await service.scoped_case(db, cid, store=store)
    order = await lock_order(db, case.order_id, store)
    case = await service.scoped_case(db, cid, store=store, lock=True)
    r = await db.get(CustomerReturn, cid, with_for_update=True)
    if not r or r.state != "REVIEWED" or not r.received_bin_id:
        raise CommandProblem(409, "RETURN_REVIEW_REQUIRED")
    entry = next((line for line in r.lines if line["scan_id"] == str(scan_id)), None)
    if not entry or entry.get("disposition") != "DISPOSAL_REQUIRED":
        raise CommandProblem(409, "RETURN_DISPOSAL_NOT_APPROVED")
    if entry.get("disposal_request_id"):
        prior = await db.get(InventoryRequest, UUID(entry["disposal_request_id"]))
        if prior and prior.state != "REJECTED":
            raise CommandProblem(409, "RETURN_DISPOSAL_ALREADY_REQUESTED")
    source = (await source_lines(db, order)).get(str(scan_id))
    if source is None:
        raise CommandProblem(409, "RETURN_STOCK_RECONCILIATION_REQUIRED")
    stock = await lock_custody(db, store, source[1].lot_id)
    operations._available_for_disposal(stock, r.received_bin_id, "RETURNED", entry["quantity"])
    request = await operations._create_request(
        db,
        stock,
        r.received_bin_id,
        actor,
        key,
        "DISPOSAL",
        entry["quantity"],
        reason,
        evidence_id,
        cause="RETURNED",
    )
    r.lines = [
        dict(line, disposal_request_id=str(request.id)) if line["scan_id"] == str(scan_id) else line
        for line in r.lines
    ]
    r.revision += 1
    await db.flush()
    return await plan(db, case, order)

from asyncio import gather
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from sqlalchemy import func, select, text, update
from sqlalchemy.exc import DBAPIError
from test_publication import (
    Scenario,
    Sessions,
    assert_problem,
    prepare_product,
)
from test_publication import (
    scenario as publication_scenario,
)

from app.modules.audit.models import AuditEvent
from app.modules.catalogue.models import ProductVersion
from app.modules.catalogue.publication import eligible_allocation_lots
from app.modules.catalogue.publication_models import CategoryPublicationPolicy
from app.modules.catalogue.versions import store_date
from app.modules.identity.assignments import grant_role, revoke_role
from app.modules.identity.authorization import RoleCode
from app.modules.inventory.expiry import expiry_state, process_expiry
from app.modules.inventory.integrity_models import (
    BlockedCustody,
    InventoryException,
    LotBinBalance,
    MovementDetail,
    ReconciliationRun,
)
from app.modules.inventory.models import Bin, Lot, StockMovement, StoreInventory
from app.worker.inventory_tasks import run_maintenance

scenario = publication_scenario


def path(s: Scenario, resource: str, *, manager: bool = False) -> str:
    return f"/v1/{'manager' if manager else 'staff'}/stores/{s.store}/inventory/{resource}"


async def post(s: Scenario, resource: str, data: dict | None = None, *, manager=False, key=None):
    return await s.client.post(
        path(s, resource, manager=manager),
        json=data,
        headers={"Idempotency-Key": str(key or uuid4())},
    )


def success(response):
    assert response.status_code == 200, response.text
    return response.json()


async def detail(s: Scenario):
    return success(await s.client.get(path(s, f"lots/{s.lot}")))


async def _public_lot(s: Scenario):
    await prepare_product(s)
    verified = success(await s.lot_action("verify"))
    released = success(await s.lot_action("release", verified["decision_id"]))
    success(await s.command(f"/manager/prices/{s.version}", s.price_body()))
    success(await s.command(f"/manager/listings/{s.version}/enable", {"expected_revision": 1}))
    return released


def location(s: Scenario):
    return {"lot_id": str(s.lot), "bin_id": str(s.bin_id)}


async def damage(s: Scenario, quantity: int, *, source=None, cause="DAMAGE"):
    current = await detail(s)
    return await post(
        s,
        "damage-reports",
        location(s)
        | {
            "quantity": quantity,
            "expected_revision": current["revision"],
            "source_cause": source,
            "cause": cause,
            "reason": "Outer packaging compromised",
            "evidence_id": str(s.evidence["LOT"]),
        },
    )


@pytest.mark.parametrize("cause,manager", [("DAMAGE", False), ("OTHER", False), ("RECALL", True)])
async def test_partial_custody_releases_only_receiving_units(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    cause: str,
    manager: bool,
) -> None:
    s = scenario
    await prepare_product(s)
    s.actor = s.checker if manager else s.receiver
    success(await damage(s, 3, source="RECEIVING", cause=cause))
    held = await detail(s)
    assert held["blocked_cause"] == "MIXED"
    assert {x["cause"]: x["quantity"] for x in held["bins"][0]["holds"]} == {
        cause: 3,
        "RECEIVING": 9,
    }
    s.actor = s.checker
    verified = success(await s.lot_action("verify"))
    assert success(await s.lot_action("release", verified["decision_id"]))["moved_quantity"] == 9
    released = await detail(s)
    assert (released["physical_on_hand"], released["available"], released["blocked_on_hand"]) == (
        12,
        9,
        3,
    )
    assert released["bins"][0]["holds"] == [{"cause": cause, "quantity": 3}]
    async with concurrent_sessions() as db:
        movement = await db.scalar(
            select(StockMovement).where(StockMovement.kind == "QUARANTINE_RELEASE")
        )
        detail_row = await db.get(MovementDetail, movement.id)
        assert detail_row.before["lot"]["blocked_on_hand"] == 12
        assert detail_row.after["lot"]["blocked_on_hand"] == 3


async def create_count(s: Scenario, recount_of_id=None):
    return success(
        await post(s, "counts", {"locations": [location(s)], "recount_of_id": recount_of_id})
    )


def count_body(s: Scenario, count: dict, quantity: int):
    line = count["lines"][0]
    return {
        "observations": [
            {
                "line_id": line["id"],
                "expected_revision": line["revision"],
                "quantity": quantity,
                "remarks": "Shelf and in-place quarantine counted",
                "observed_at": datetime.now(UTC).isoformat(),
                "evidence_id": str(s.evidence["LOT"]),
            }
        ]
    }


def adjustment_body(s: Scenario, count: dict, delta=-2):
    line = count["lines"][0]
    return {
        "count_line_id": line["id"],
        "expected_revision": line["revision"],
        "delta": delta,
        "reason": "Investigated counted shortage",
        "evidence_id": str(s.evidence["LOT"]),
    }


async def reviewed_adjustment(s: Scenario):
    s.actor = s.receiver
    count = await create_count(s)
    result = success(await post(s, f"counts/{count['id']}/submit", count_body(s, count, 10)))
    assert result["review_status"] == "PENDING"
    s.actor = s.checker
    assert (
        success(
            await post(
                s,
                f"counts/{count['id']}/review",
                {"action": "accept", "reason": "Reviewed evidence"},
                manager=True,
            )
        )["review_status"]
        == "REVIEWED"
    )
    s.actor = s.receiver
    request = success(await post(s, "adjustments", adjustment_body(s, count)))
    s.actor = s.checker
    return count, request


def approve_body(request: dict):
    return {
        "action": "approve",
        "expected_revision": request["revision"],
        "reason": "Independent review",
    }


async def test_count_is_observation_and_exact_duplicate_replays(
    scenario: Scenario, concurrent_sessions: Sessions
):
    s = scenario
    s.actor = s.receiver
    count = await create_count(s)
    key = uuid4()
    body = count_body(s, count, 10)
    endpoint = f"counts/{count['id']}/submit"
    first = success(await post(s, endpoint, body, key=key))
    assert success(await post(s, endpoint, body, key=key)) == first
    assert_problem(await post(s, endpoint, body, key=uuid4()), 409, "COUNT_ALREADY_SUBMITTED")
    assert_problem(
        await post(s, endpoint, count_body(s, count, 9), key=key), 409, "IDEMPOTENCY_CONFLICT"
    )
    assert first["lines"][0]["discrepancy"] == -2
    assert (await detail(s))["physical_on_hand"] == 12
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(StockMovement)) == 1
        assert (
            await db.scalar(
                select(AuditEvent.actor_user_id).where(
                    AuditEvent.action == "inventory.count.submit",
                    AuditEvent.request_id == key,
                )
            )
            == s.receiver
        )


async def test_scope_and_role_checks_on_counts_requests_and_exceptions(scenario: Scenario):
    s = scenario
    data = {"locations": [location(s)]}
    assert_problem(await post(s, "counts", data), 403, "STORE_SCOPE_DENIED")
    s.actor = s.receiver
    count = await create_count(s)
    endpoint = path(s, f"counts/{count['id']}").replace(str(s.store), str(s.other_store))
    assert_problem(await s.client.get(endpoint), 403, "STORE_SCOPE_DENIED")
    assert_problem(
        await s.client.get(path(s, "exceptions", manager=True)), 403, "STORE_SCOPE_DENIED"
    )
    assert_problem(await s.client.get(path(s, "health", manager=True)), 403, "STORE_SCOPE_DENIED")
    s.actor = s.admin
    assert_problem(await s.client.get(endpoint), 404, "COUNT_SESSION_NOT_FOUND")
    assert_problem(
        await post(s, "adjustments", adjustment_body(s, count)), 403, "STORE_SCOPE_DENIED"
    )
    assert_problem(
        await s.client.get(path(s, f"lots/{s.lot}").replace(str(s.store), str(s.other_store))),
        404,
        "LOT_NOT_FOUND",
    )


async def test_stale_count_is_persisted_and_requires_linked_recount(scenario: Scenario):
    s = scenario
    s.actor = s.receiver
    count = await create_count(s)
    success(await damage(s, 1, source="RECEIVING"))
    submitted = success(await post(s, f"counts/{count['id']}/submit", count_body(s, count, 11)))
    assert submitted["review_status"] == "STALE"
    s.actor = s.checker
    reviewed = success(
        await post(
            s,
            f"counts/{count['id']}/review",
            {
                "action": "accept",
                "reason": "Recount after custody changed",
            },
            manager=True,
        )
    )
    assert reviewed["review_status"] == "RECOUNT_REQUIRED"
    s.actor = s.receiver
    assert_problem(
        await post(s, "adjustments", adjustment_body(s, count)), 409, "COUNT_REVIEW_REQUIRED"
    )
    recount = await create_count(s, count["id"])
    assert recount["recount_of_id"] == count["id"]
    assert recount["lines"][0]["revision"] > count["lines"][0]["revision"]


async def test_positive_adjustment_requires_receiving(scenario: Scenario):
    s = scenario
    s.actor = s.receiver
    count = await create_count(s)
    assert_problem(
        await post(s, "adjustments", adjustment_body(s, count, delta=3)),
        422,
        "POSITIVE_ADJUSTMENT_REQUIRES_RECEIVING",
    )


async def test_independent_adjustment_executes_once_with_audit(
    scenario: Scenario, concurrent_sessions: Sessions
):
    s = scenario
    await _public_lot(s)
    _, request = await reviewed_adjustment(s)
    async with concurrent_sessions() as db:
        await revoke_role(db, s.receiver_grant)
        await grant_role(
            db, user_id=s.receiver, role=RoleCode.MANAGER, store_id=s.store, request_id=uuid4()
        )
    endpoint = f"requests/{request['id']}/decision"
    s.actor = s.receiver
    assert_problem(
        await post(s, endpoint, approve_body(request), manager=True), 403, "MAKER_CHECKER_VIOLATION"
    )
    s.actor = s.checker
    key = uuid4()
    first, second = await gather(
        *(post(s, endpoint, approve_body(request), manager=True, key=key) for _ in range(2))
    )
    assert success(first) == success(second)
    assert first.json()["state"] == "APPROVED"
    assert (await detail(s))["physical_on_hand"] == 10
    async with concurrent_sessions() as db:
        move = await db.scalar(select(StockMovement).where(StockMovement.kind == "ADJUSTMENT"))
        assert (
            move.operation_id,
            move.actor_user_id,
            move.physical_delta,
            move.sellable_delta,
        ) == (
            UUID(request["id"]),
            s.checker,
            -2,
            -2,
        )
        context = await db.get(MovementDetail, move.id)
        assert context.approval_actor_id == s.checker
        assert context.request_id == key
        assert context.before["store_sku"]["physical_on_hand"] == 12
        assert context.after["store_sku"]["physical_on_hand"] == 10
        assert (
            await db.scalar(
                select(func.count())
                .select_from(AuditEvent)
                .where(
                    AuditEvent.request_id == key,
                    AuditEvent.actor_user_id == s.checker,
                )
            )
            == 2
        )


async def test_adjustment_cannot_use_blocked_or_negative_stock(scenario: Scenario):
    s = scenario
    _, request = await reviewed_adjustment(s)
    assert_problem(
        await post(s, f"requests/{request['id']}/decision", approve_body(request), manager=True),
        409,
        "INSUFFICIENT_CUSTODY",
    )
    assert (await detail(s))["physical_on_hand"] == 12
    listed = success(await s.client.get(path(s, "requests", manager=True)))
    assert listed["items"][0]["state"] == "PENDING"


async def test_adjustment_rolls_back_if_ledger_rejects_insert(
    scenario: Scenario, concurrent_sessions: Sessions
):
    s = scenario
    await _public_lot(s)
    _, request = await reviewed_adjustment(s)
    async with concurrent_sessions() as db:
        await db.execute(
            text("""
            CREATE FUNCTION fail_adjustment_test() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                IF NEW.kind = 'ADJUSTMENT' THEN RAISE EXCEPTION 'forced ledger failure'; END IF;
                RETURN NEW;
            END;
            $$
        """)
        )
        await db.execute(
            text("""
            CREATE TRIGGER fail_adjustment_test BEFORE INSERT ON stock_movements
            FOR EACH ROW EXECUTE FUNCTION fail_adjustment_test()
        """)
        )
    with pytest.raises(DBAPIError, match="forced ledger failure"):
        await post(s, f"requests/{request['id']}/decision", approve_body(request), manager=True)
    assert (await detail(s))["physical_on_hand"] == 12
    assert (
        success(await s.client.get(path(s, "requests", manager=True)))["items"][0]["state"]
        == "PENDING"
    )


async def test_observation_and_movement_history_are_immutable(
    scenario: Scenario, concurrent_sessions: Sessions
):
    s = scenario
    await _public_lot(s)
    await reviewed_adjustment(s)
    for sql in (
        "UPDATE stock_movements SET reason = 'rewritten'",
        "DELETE FROM stock_movement_details",
        "UPDATE stock_count_lines SET observed = 0",
    ):
        with pytest.raises(DBAPIError, match="append-only"):
            async with concurrent_sessions() as db:
                await db.execute(text(sql))


@pytest.mark.parametrize("cause", ["DAMAGE", "EXPIRY", "SHORT_SHELF_LIFE"])
async def test_disposal_is_separate_from_block_and_records_wastage(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    cause: str,
):
    s = scenario
    await _public_lot(s)
    if cause == "DAMAGE":
        s.actor = s.receiver
        report = success(await damage(s, 2))
    else:
        now = datetime.now(UTC)
        async with concurrent_sessions() as db:
            lot = await db.get(Lot, s.lot)
            lot.expires_on = store_date(now, "Asia/Kolkata") + timedelta(
                days=1 if cause != "EXPIRY" else 0
            )
            await db.flush()
            assert await process_expiry(db, s.store, s.lot, now, "Asia/Kolkata", uuid4())
        s.actor = s.receiver
    held = await detail(s)
    assert held["physical_on_hand"] == 12
    assert held["blocked_on_hand"] >= 2
    data = location(s) | {
        "expected_revision": held["revision"],
        "quantity": 2,
        "cause": cause,
        "reason": "Documented disposal",
        "evidence_id": str(s.evidence["LOT"]),
    }
    if cause == "DAMAGE":
        assert_problem(await post(s, "disposals", data), 409, "USE_LINKED_DAMAGE_DISPOSAL")
        assert (await detail(s))["physical_on_hand"] == 12
        s.actor = s.checker
        request = success(
            await post(
                s,
                f"damage-reports/{report['id']}/disposal/approve",
                {"confirmed": True, "expected_revision": held["revision"]},
                manager=True,
            )
        )
        assert request["damage_observation_id"] == report["id"]
        assert request["state"] == "APPROVED"
    else:
        if cause == "EXPIRY":
            queue = path(s, "expired-stock")
            ready = success(await s.client.get(queue))
            assert ready["total"] == 1
            (row,) = ready["items"]
            assert row["lot_id"] == str(s.lot) and row["bin_id"] == str(s.bin_id)
            assert row["quantity"] == 12 and row["revision"] == held["revision"]
            assert row["bin_code"] and row["product_name"]
            assert success(await s.client.get(queue, params={"offset": 1}))["items"] == []
            key = uuid4()
            request = success(await post(s, "disposals", data, key=key))
            assert success(await post(s, "disposals", data, key=key)) == request
            assert_problem(await post(s, "disposals", data), 409, "EXPIRY_DISPOSAL_PENDING")
            assert success(await s.client.get(queue)) == {"total": 0, "items": []}
        else:
            assert success(await s.client.get(path(s, "expired-stock")))["total"] == 0
            request = success(await post(s, "disposals", data))
        assert (await detail(s))["physical_on_hand"] == 12
        s.actor = s.checker
        assert (
            success(
                await post(
                    s, f"requests/{request['id']}/decision", approve_body(request), manager=True
                )
            )["state"]
            == "APPROVED"
        )
    assert (await detail(s))["physical_on_hand"] == 10
    if cause == "EXPIRY":
        s.actor = s.receiver
        remaining = success(await s.client.get(queue))
        assert remaining["items"][0]["quantity"] == 10
    async with concurrent_sessions() as db:
        move = await db.scalar(select(StockMovement).where(StockMovement.kind == "WASTAGE"))
        assert (move.physical_delta, move.blocked_delta, move.sellable_delta) == (-2, -2, 0)


async def test_bin_transfer_keeps_stock_and_cause_and_rejects_other_store(
    scenario: Scenario,
    concurrent_sessions: Sessions,
):
    s = scenario
    s.actor = s.receiver
    async with concurrent_sessions() as db:
        destination = Bin(store_id=s.store, code="QUARANTINE")
        foreign = Bin(store_id=s.other_store, code="FOREIGN")
        db.add_all([destination, foreign])
        await db.flush()
        destination_id, foreign_id = destination.id, foreign.id
    data = location(s) | {
        "expected_revision": (await detail(s))["revision"],
        "quantity": 4,
        "cause": "RECEIVING",
        "reason": "Move to cage",
        "destination_bin_id": str(destination_id),
    }
    assert_problem(
        await post(s, "bin-transfers", data | {"destination_bin_id": str(foreign_id)}),
        404,
        "BIN_NOT_FOUND",
    )
    transfer = success(await post(s, "bin-transfers", data))
    after = await detail(s)
    assert after["physical_on_hand"] == after["blocked_on_hand"] == 12
    assert {row["bin_id"]: row["holds"][0]["quantity"] for row in after["bins"]} == {
        str(s.bin_id): 8,
        str(destination_id): 4,
    }
    async with concurrent_sessions() as db:
        move = await db.get(StockMovement, UUID(transfer["movement_id"]))
        assert (move.kind, move.physical_delta, move.blocked_delta) == ("BIN_MOVE", 0, 0)


async def test_concurrent_bin_operations_recheck_revision_under_lock(
    scenario: Scenario,
    concurrent_sessions: Sessions,
):
    s = scenario
    s.actor = s.receiver
    async with concurrent_sessions() as db:
        row = Bin(store_id=s.store, code="SECOND")
        db.add(row)
        await db.flush()
        destination = row.id
    data = location(s) | {
        "expected_revision": (await detail(s))["revision"],
        "quantity": 8,
        "cause": "RECEIVING",
        "reason": "Move stock",
        "destination_bin_id": str(destination),
    }
    results = await gather(post(s, "bin-transfers", data), post(s, "bin-transfers", data))
    assert sorted(x.status_code for x in results) == [200, 409]
    assert_problem(
        next(x for x in results if x.status_code == 409), 409, "INVENTORY_REVISION_CONFLICT"
    )
    assert (await detail(s))["physical_on_hand"] == 12


async def test_reconciliation_details_and_acknowledgement_do_not_repair_stock(
    scenario: Scenario,
    concurrent_sessions: Sessions,
):
    s = scenario
    async with concurrent_sessions() as db:
        await db.execute(update(StoreInventory).values(physical_on_hand=13, blocked_on_hand=13))
        await db.execute(update(Lot).values(physical_on_hand=11, blocked_on_hand=11))
        await db.execute(update(BlockedCustody).values(quantity=10))
    run = success(await post(s, "reconciliation", manager=True))
    report = success(await s.client.get(path(s, f"reconciliation/{run['id']}", manager=True)))
    assert run["issue_count"] == 4
    assert {item["code"] for item in report["findings"]} == {
        "STORE_SKU_MISMATCH",
        "LOT_BIN_MISMATCH",
        "LEDGER_MISMATCH",
        "BLOCKED_CLASSIFICATION_REQUIRED",
    }
    listed = success(await s.client.get(path(s, "exceptions", manager=True)))["items"]
    health = path(s, "health", manager=True)
    dashboard = success(await s.client.get(health, params={"limit": 2}))
    assert dashboard["attention"] == 4 and dashboard["critical"] == 0
    assert dashboard["unaffected_skus"] == 0 and dashboard["has_more"]
    assert dashboard["latest"]["id"] == run["id"]
    assert all(item["product_name"] for item in report["findings"])
    assert all(item["batch_no"] for item in report["findings"] if item["lot_id"])
    assert len(success(await s.client.get(health, params={"offset": 2}))["items"]) == 2
    example = listed[0]
    ack = success(
        await post(
            s,
            f"exceptions/{example['id']}/acknowledge",
            {
                "reason": "Investigating physical inventory",
            },
            manager=True,
        )
    )
    assert ack["acknowledged_by"] == str(s.checker) and ack["resolved_at"] is None
    reviewed = success(await s.client.get(health, params={"section": "reviewed"}))
    assert reviewed["reviewed"] == 1 and reviewed["attention"] == 4
    assert reviewed["items"][0]["id"] == example["id"]
    assert success(await s.client.get(health, params={"section": "checks"}))["checks"] == [run]
    success(await post(s, "reconciliation", manager=True))
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(InventoryException)) == 4
        assert (await db.get(Lot, s.lot)).physical_on_hand == 11
        assert await db.scalar(select(func.count()).select_from(StockMovement)) == 1


class ScopedFactory:
    def __init__(self, sessions: Sessions):
        self.sessions = sessions

    def begin(self):
        return self.sessions()


async def test_policy_changes_are_reevaluated_and_scheduled_retries_are_idempotent(
    scenario: Scenario,
    concurrent_sessions: Sessions,
):
    s = scenario
    await _public_lot(s)
    now = datetime.now(UTC)
    async with concurrent_sessions() as db:
        policy = await db.get(CategoryPublicationPolicy, s.category)
        policy.min_shelf_life_days = 60
    assert success(await s.public())["items"] == []
    key = uuid4()
    factory = ScopedFactory(concurrent_sessions)
    first, second = await gather(
        run_maintenance("expiry", key, at=now, session_factory=factory),
        run_maintenance("expiry", key, at=now, session_factory=factory),
    )
    assert sorted([first, second]) == [0, 1]
    held = await detail(s)
    assert held["blocked_cause"] == "SHORT_SHELF_LIFE" and held["physical_on_hand"] == 12
    key = uuid4()
    await gather(
        *(run_maintenance("reconcile", key, at=now, session_factory=factory) for _ in range(2))
    )
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(ReconciliationRun)) == 2
        assert await db.scalar(select(func.count()).select_from(StockMovement)) == 3


async def test_expiry_racing_release_cannot_resurrect_expired_stock(
    scenario: Scenario,
    concurrent_sessions: Sessions,
):
    s = scenario
    await prepare_product(s)
    verified = success(await s.lot_action("verify"))
    now = datetime.now(UTC)
    async with concurrent_sessions() as db:
        (await db.get(Lot, s.lot)).expires_on = store_date(now, "Asia/Kolkata")

    async def expire():
        async with concurrent_sessions() as db:
            return await process_expiry(db, s.store, s.lot, now, "Asia/Kolkata", uuid4())

    response, moved = await gather(s.lot_action("release", verified["decision_id"]), expire())
    assert moved
    assert response.status_code == 409
    assert response.json()["detail"]["code"] in {"LOT_DECISION_FINAL", "LOT_INELIGIBLE"}
    after = await detail(s)
    assert (after["status"], after["available"], after["physical_on_hand"]) == ("EXPIRED", 0, 12)


@pytest.mark.parametrize("picked", [False, True])
async def test_safety_hold_persists_without_releasing_allocations(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    picked: bool,
):
    s = scenario
    released = await _public_lot(s)
    assert len(success(await s.public())["items"]) == 1
    async with concurrent_sessions() as db:
        for model in (Lot, StoreInventory, LotBinBalance):
            patch = {"picked_for_orders": 1, "sellable_on_hand": 11} if picked else {"reserved": 1}
            await db.execute(update(model).values(**patch))
    assert_problem(
        await s.lot_action("hold", released["decision_id"]), 409, "STOCK_RECONCILIATION_REQUIRED"
    )
    lot = await detail(s)
    assert lot["safety_hold"] and lot["physical_on_hand"] == 12
    assert lot["picked_for_orders" if picked else "reserved"] == 1
    health = path(s, "health", manager=True)
    summary = success(await s.client.get(health, params={"section": "critical"}))
    assert summary["critical"] == 1 and summary["unaffected_skus"] == 0
    assert summary["items"][0]["critical"] and summary["items"][0]["product_name"]
    assert success(await s.public())["items"] == []
    assert success(await s.client.get(path(s, "exceptions", manager=True)))["items"][0]["code"] == (
        "SAFETY_HOLD_RECONCILIATION_REQUIRED"
    )


async def test_public_and_future_fefo_exclude_expired_before_worker(
    scenario: Scenario, concurrent_sessions: Sessions
):
    s = scenario
    await _public_lot(s)
    async with concurrent_sessions() as db:
        eligible = await eligible_allocation_lots(
            db, s.store, await db.get(ProductVersion, s.version), at=datetime.now(UTC)
        )
        assert [lot.id for lot in eligible] == [s.lot]
        lot = await db.get(Lot, s.lot)
        lot.expires_on = store_date(datetime.now(UTC), "Asia/Kolkata")
    assert success(await s.public())["items"] == []
    expired = success(await s.client.get(path(s, "expiry"), params={"state": "EXPIRY"}))
    assert expired["items"][0]["id"] == str(s.lot)
    assert expired["items"][0]["status"] == "LIVE"


@pytest.mark.parametrize(
    "days,required,result",
    [
        (None, True, "MISSING_EXPIRY"),
        (None, False, "CURRENT"),
        (0, False, "EXPIRY"),
        (2, True, "SHORT_SHELF_LIFE"),
        (3, True, "NEAR_EXPIRY"),
        (8, True, "CURRENT"),
    ],
)
def test_expiry_uses_store_date_and_minimum_shelf_life(days, required, result):
    at = datetime(2026, 12, 5, 19, tzinfo=UTC)
    today = store_date(at, "Asia/Kolkata")
    assert today.day == 6
    expires_on = None if days is None else today + timedelta(days=days)
    assert (
        expiry_state(expires_on, today=today, earliest=today + timedelta(days=3), required=required)
        == result
    )


@pytest.mark.parametrize("expires_before_verification", [True, False])
async def test_expired_assembly_recovery(
    scenario: Scenario, concurrent_sessions: Sessions, expires_before_verification
):
    from dataclasses import replace

    from app.modules.catalogue.barcodes import BarcodeScheme
    from app.modules.catalogue.combo_recipes import RecipeCreate, create_recipe
    from app.modules.catalogue.intake import intake_snapshot, materialize
    from app.modules.identity.authorization import ActorContext
    from app.modules.inventory.assembly import Assemble, assemble
    from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission, post_receipt

    s = scenario
    await _public_lot(s)
    now = datetime.now(UTC)
    today = store_date(now, "Asia/Kolkata")
    async with concurrent_sessions() as db:
        original = await db.get(ProductVersion, s.version)
        snapshot = await intake_snapshot(db, original)
        v, _ = await materialize(
            db,
            store_id=s.store,
            actor_id=s.maker,
            contributors={s.maker},
            scheme=BarcodeScheme.INTERNAL,
            code="SOAP",
            sku_id=None,
            base=None,
            data=snapshot.model_copy(update={"name": "Soap"}),
        )
        receipt = await post_receipt(
            db,
            ActorContext(s.receiver),
            ReceiptSubmission(
                store_id=s.store,
                supplier_id=s.supplier,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=v.id,
                        bin_id=s.bin_id,
                        batch_no="B2",
                        expires_on=today + timedelta(days=10),
                        pack_mrp_paise=5000,
                        quantity=6,
                    )
                ],
            ),
        )
        second = replace(s, version=v.id, sku=v.sku_id, lot=receipt.lot_ids[0])
        tax = original.tax_classification_id
    await _public_lot(second)
    async with concurrent_sessions() as db:
        recipe = await create_recipe(
            db,
            s.store,
            RecipeCreate(
                name="Gift pack",
                brand="Fixture",
                product_type="PREASSEMBLED_COMBO",
                reason="Test pack",
                is_packaged_food=False,
                category_id=s.category,
                tax_classification_id=tax,
                mrp_paise=12000,
                components=[
                    {"sku_code": "CLEANER", "quantity": 2, "free_quantity": 0},
                    {"sku_code": "SOAP", "quantity": 1, "free_quantity": 0},
                ],
            ),
            s.maker,
            uuid4(),
        )
        pack = await assemble(
            db,
            s.store,
            s.maker,
            uuid4(),
            Assemble(
                product_version_id=recipe.product_version_id,
                destination_bin_id=s.bin_id,
                quantity=2,
                sources=[{"lot_id": lot, "bin_id": s.bin_id} for lot in (s.lot, second.lot)],
            ),
        )
        for lot_id in (second.lot, pack.lot_id):
            lot = await db.get(Lot, lot_id)
            lot.expires_on = today
            await db.flush()
            await process_expiry(db, s.store, lot_id, now, "Asia/Kolkata", uuid4())
    s.actor = s.receiver
    ready = success(await s.client.get(path(s, "expired-stock")))["items"]
    row = next(x for x in ready if x["lot_id"] == str(pack.lot_id))
    assert {x["lot_id"]: x["eligible"] for x in row["components"]} == {
        str(s.lot): True,
        str(second.lot): False,
    }
    data = {
        "lot_id": row["lot_id"],
        "bin_id": row["bin_id"],
        "expected_revision": row["revision"],
        "cause": "EXPIRY",
        "quantity": 1,
        "reason": "Dismantle pack",
        "evidence_id": str(s.evidence["LOT"]),
    }
    assert_problem(
        await post(s, "disposals", data | {"recover_lot_ids": [str(second.lot)]}),
        409,
        "RECOVERY_COMPONENT_UNAVAILABLE",
    )
    data["recover_lot_ids"] = [str(s.lot)]
    key = uuid4()
    request = success(await post(s, "disposals", data, key=key))
    assert success(await post(s, "disposals", data, key=key)) == request
    s.actor = s.checker
    decision = f"requests/{request['id']}/decision"
    # A later hold must abort the entire operation, including the parent deduction.
    async with concurrent_sessions() as db:
        (await db.get(Lot, s.lot)).safety_hold = True
    assert_problem(
        await post(s, decision, approve_body(request), manager=True), 409, "ASSEMBLY_SOURCE_UNSAFE"
    )
    async with concurrent_sessions() as db:
        assert (await db.get(Lot, pack.lot_id)).physical_on_hand == 2
        assert not await db.scalar(
            select(StockMovement.id).where(StockMovement.kind == "DISMANTLE")
        )
        (await db.get(Lot, s.lot)).safety_hold = False
    key = uuid4()
    approved = success(await post(s, decision, approve_body(request), manager=True, key=key))
    assert (
        success(await post(s, decision, approve_body(request), manager=True, key=key)) == approved
    )
    assert {x["state"] for x in approved["recovery"]} == {"BLOCKED", "WASTED"}
    async with concurrent_sessions() as db:
        assert (await db.get(Lot, pack.lot_id)).physical_on_hand == 1
        source = await db.get(Lot, s.lot)
        assert (source.physical_on_hand, source.sellable_on_hand, source.blocked_on_hand) == (
            10,
            8,
            2,
        )
        assert (await db.get(Lot, second.lot)).physical_on_hand == 4
        assert (
            await db.scalar(
                select(StockMovement.physical_delta).where(StockMovement.kind == "WASTAGE")
            )
            == -1
        )
    pending = path(s, "requests", manager=True) + "?recovery_pending=true"
    assert success(await s.client.get(pending))["items"][0]["id"] == request["id"]
    verify = f"requests/{request['id']}/recovery/{s.lot}"
    body = {"action": "release", "confirmed": True, "reason": "Checked sealed units"}
    s.actor = s.receiver
    assert_problem(await post(s, verify, body, manager=True), 403, "STORE_SCOPE_DENIED")
    s.actor = s.checker
    key = uuid4()
    s.actor = s.maker
    assert_problem(await post(s, verify, body, manager=True), 403, "MAKER_CHECKER_VIOLATION")
    s.actor = s.checker
    if expires_before_verification:
        async with concurrent_sessions() as db:
            source = await db.get(Lot, s.lot)
            source.expires_on = today
        assert_problem(await post(s, verify, body, manager=True), 409, "ASSEMBLY_SOURCE_EXPIRY")
        body["action"] = "discard"
        body["reason"] = "Expired during inspection"
    done = success(await post(s, verify, body, manager=True, key=key))
    assert success(await post(s, verify, body, manager=True, key=key)) == done
    assert not success(await s.client.get(pending))["items"]
    assert_problem(await post(s, verify, body, manager=True), 409, "RECOVERY_NOT_PENDING")
    async with concurrent_sessions() as db:
        source = await db.get(Lot, s.lot)
        expected = 8 if expires_before_verification else 10
        assert (source.physical_on_hand, source.sellable_on_hand, source.blocked_on_hand) == (
            expected,
            expected,
            0,
        )

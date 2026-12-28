from asyncio import gather
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from conftest import historical_schema
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select, text, update
from sqlalchemy.engine import Connection
from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from alembic import command
from app.core.effective import EffectiveConfig
from app.db.session import get_db_session
from app.main import app
from app.modules.audit.models import AuditEvent
from app.modules.catalogue.publication_models import PublicationCommand
from app.modules.delivery_capacity.models import CapacityWindow
from app.modules.delivery_capacity.service import capacity_availability, generate_windows
from app.modules.delivery_pricing.models import DeliveryFeeRule
from app.modules.delivery_pricing.service import resolve_fee
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import RoleCode
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.models import User
from app.modules.identity.sessions import start_session
from app.modules.platform.models import (
    LegalEntity,
    ServiceArea,
    ServiceAreaPostalCode,
    Store,
    StoreServiceArea,
)
from app.modules.platform.operating import operating_calendar
from app.modules.platform.operating_models import StoreClosure
from app.modules.taxation.models import TaxClassification

Sessions = Callable[[], AbstractAsyncContextManager[AsyncSession]]
ADDRESS = "/v1/customer/addresses"


@dataclass
class Fixture:
    client: AsyncClient
    sessions: Sessions
    at: datetime
    local_day: str
    store: UUID
    secondary: UUID
    area: UUID
    tax: UUID
    actors: dict[str, UUID]
    tokens: dict[str, str]

    def root(self, role: str = "admin", store: UUID | None = None) -> str:
        return f"/v1/{role}/stores/{store or self.store}"

    def headers(self, actor: str, key: UUID | None = None) -> dict[str, str]:
        return {
            "Authorization": f"Bearer {self.tokens[actor]}",
            "Idempotency-Key": str(key or uuid4()),
        }

    async def post(self, route: str, body: dict, actor: str = "admin", key: UUID | None = None):
        return await self.client.post(route, json=body, headers=self.headers(actor, key))

    async def get(self, route: str, actor: str = "customer", **params):
        return await self.client.get(route, headers=self.headers(actor), params=params)


@pytest.fixture
async def delivery(concurrent_sessions: Sessions) -> AsyncIterator[Fixture]:
    now = datetime.now(UTC)
    async with concurrent_sessions() as db:
        entity = LegalEntity(code="DEL", legal_name="Delivery entity")
        area = ServiceArea(code="AREA", name="Test coverage")
        tax = TaxClassification(code="SERVICE_TEST", description="Test delivery tax classification")
        users = {
            name: User(account_type="CUSTOMER" if name in {"customer", "other"} else "STAFF")
            for name in ("admin", "manager", "receiver", "customer", "other")
        }
        db.add_all([entity, area, tax, *users.values()])
        await db.flush()
        store = Store(code="A", name="Store A", legal_entity_id=entity.id)
        secondary = Store(code="B", name="Store B", legal_entity_id=entity.id)
        db.add_all([store, secondary])
        await db.flush()
        db.add_all(
            [
                ServiceAreaPostalCode(service_area_id=area.id, postal_code="560001"),
                StoreServiceArea(store_id=store.id, service_area_id=area.id, priority=10),
                StoreServiceArea(store_id=secondary.id, service_area_id=area.id, priority=20),
                CustomerProfile(
                    user_id=users["customer"].id, phone_e164="+919810000001", phone_verified_at=now
                ),
                CustomerProfile(
                    user_id=users["other"].id, phone_e164="+919810000002", phone_verified_at=now
                ),
            ]
        )
        for name, role, scope in (
            ("admin", RoleCode.SUPER_ADMIN, None),
            ("manager", RoleCode.MANAGER, store.id),
            ("receiver", RoleCode.RECEIVER, store.id),
            ("customer", RoleCode.CUSTOMER, None),
            ("other", RoleCode.CUSTOMER, None),
        ):
            await grant_role(
                db, user_id=users[name].id, role=role, request_id=uuid4(), store_id=scope
            )
        tokens = {}
        for name, user in users.items():
            session = await start_session(
                db,
                user.id,
                user.account_type,
                now,
                mfa_verified_at=now if name in {"admin", "manager"} else None,
            )
            tokens[name] = session.access_token
        tokens["admin-no-mfa"] = (
            await start_session(db, users["admin"].id, "STAFF", now)
        ).access_token
        ids = store.id, secondary.id, area.id, tax.id
        actors = {name: user.id for name, user in users.items()}

    async def override():
        async with concurrent_sessions() as db:
            yield db

    app.dependency_overrides[get_db_session] = override
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            local = now + timedelta(hours=5, minutes=30)
            yield Fixture(
                client, concurrent_sessions, now, local.date().isoformat(), *ids, actors, tokens
            )
    finally:
        app.dependency_overrides.pop(get_db_session)


def good(response, status=200):
    assert response.status_code == status, response.text
    return response.json()


def problem(response, status, code):
    assert response.status_code == status, response.text
    assert response.json()["detail"]["code"] == code


def address(**changes):
    return {
        "label": "Home",
        "recipient_name": "Private Recipient",
        "contact_phone": "98100-00001",
        "building": "27 Private Building",
        "street": "Market Road",
        "locality": "Main",
        "city": "Bengaluru",
        "state": "Karnataka",
        "postal_code": " 560001 ",
        **changes,
    }


async def saved(d: Fixture, **changes) -> dict:
    return good(await d.post(ADDRESS, address(**changes), "customer"), 201)


def period(d: Fixture, *, start=None, end=None, revision=0):
    return {
        "starts_at": (start or d.at - timedelta(days=1)).isoformat(),
        "ends_at": (end or d.at + timedelta(days=10)).isoformat(),
        "expected_revision": revision,
        "reason": "Reviewed service policy",
    }


def schedule_body(d: Fixture, **changes):
    day = datetime.fromisoformat(d.local_day).date()
    return {
        "effective_from": (day - timedelta(days=1)).isoformat(),
        "effective_to": (day + timedelta(days=11)).isoformat(),
        "expected_revision": 0,
        "reason": "Operating schedule approved",
        "intervals": [
            {"weekday": weekday, "opens_at": "00:00", "closes_at": "24:00"} for weekday in range(7)
        ],
        **changes,
    }


async def schedule_and_policy(d: Fixture, store=None, *, limits=None):
    root = d.root(store=store)
    good(await d.post(root + "/operating-schedules", schedule_body(d)), 201)
    return good(
        await d.post(
            root + "/capacity-policies",
            period(d)
            | {
                "max_orders": 2,
                "max_item_units": 10,
                **(limits or {}),
            },
        ),
        201,
    )


async def tax_profile(d: Fixture):
    return good(
        await d.post(
            "/v1/admin/delivery-tax-profiles",
            period(d)
            | {
                "classification_id": str(d.tax),
                "rate_basis_points": 500,
                "tax_inclusive": True,
            },
        ),
        201,
    )


def fee_body(d: Fixture, tax_id: str, **changes):
    return period(d) | {
        "service_area_id": str(d.area),
        "tax_profile_id": tax_id,
        "fee_paise": 2500,
        **changes,
    }


async def ops(d: Fixture, postal="560001"):
    return good(
        await d.client.get(
            "/v1/serviceability", params={"postal_code": postal, "operational": "true"}
        )
    )


async def test_owned_address_normalization_and_private_replay(delivery: Fixture):
    d = delivery
    key = uuid4()
    first = good(await d.post(ADDRESS, address(is_default=True), "customer", key), 201)
    assert good(await d.post(ADDRESS, address(is_default=True), "customer", key), 201) == first
    result = await d.get(f"{ADDRESS}/{first['id']}")
    record = good(result)
    assert result.headers["cache-control"] == "private, no-store"
    assert (record["contact_phone"], record["postal_code"], record["country_code"]) == (
        "+919810000001",
        "560001",
        "IN",
    )
    assert good(await d.get(ADDRESS))["items"] == [record]
    assert record["latitude"] is None and record["longitude"] is None
    async with d.sessions() as db:
        replay = await db.get(PublicationCommand, (d.actors["customer"], key))
        audit = await db.scalar(select(AuditEvent).where(AuditEvent.request_id == key))
        assert replay.result == first
        assert audit.actor_user_id == d.actors["customer"]
        assert audit.facts == {"revision": "1"}


async def test_cross_customer_reads_mutations_and_estimate_rejected(delivery: Fixture):
    entry = await saved(delivery)
    url = f"{ADDRESS}/{entry['id']}"
    for suffix in ("", "/serviceability", "/delivery-estimate"):
        problem(await delivery.get(url + suffix, "other"), 404, "ADDRESS_NOT_FOUND")
    problem(
        await delivery.post(url + "/archive", {"expected_revision": 1}, "other"),
        404,
        "ADDRESS_NOT_FOUND",
    )
    assert good(await delivery.get(ADDRESS, "other"))["items"] == []
    problem(await delivery.client.get(url), 401, "AUTHENTICATION_REQUIRED")


@pytest.mark.parametrize(
    "changes",
    [
        {"postal_code": "012345"},
        {"postal_code": "１２３４５６"},
        {"latitude": 91, "longitude": 0},
        {"latitude": 10},
        {"latitude": 0, "longitude": -181},
        {"contact_phone": "+911234567"},
        {"country_code": "US"},
    ],
)
async def test_address_rejects_invalid_input(delivery: Fixture, changes: dict):
    problem(await delivery.post(ADDRESS, address(**changes), "customer"), 422, "VALIDATION_ERROR")


async def test_address_default_race_and_controlled_archival(delivery: Fixture):
    d = delivery
    first, second = await gather(saved(d, is_default=True), saved(d, is_default=True))
    entries = good(await d.get(ADDRESS))["items"]
    default = next(row for row in entries if row["is_default"])
    assert sum(row["is_default"] for row in entries) == 1
    assert default["id"] in {first["id"], second["id"]}
    other = next(row for row in entries if not row["is_default"])
    action = f"{ADDRESS}/{other['id']}/default"
    problem(
        await d.post(action, {"expected_revision": 1}, "customer"), 409, "ADDRESS_REVISION_CONFLICT"
    )
    chosen = good(await d.post(action, {"expected_revision": other["revision"]}, "customer"))
    assert chosen["is_default"]
    archived = good(
        await d.post(
            f"{ADDRESS}/{chosen['id']}/archive",
            {"expected_revision": chosen["revision"]},
            "customer",
        )
    )
    assert archived["archived_at"] and not archived["is_default"]
    assert len(good(await d.get(ADDRESS))["items"]) == 1
    assert len(good(await d.get(ADDRESS, include_archived=True))["items"]) == 2
    problem(await d.get(f"{ADDRESS}/{chosen['id']}/delivery-estimate"), 404, "ADDRESS_NOT_FOUND")


async def test_address_update_requires_revision_and_preserves_ownership(delivery: Fixture):
    row = await saved(delivery)
    url = f"{ADDRESS}/{row['id']}"
    payload = address(label="Office", latitude="12.971600", longitude="77.594600") | {
        "expected_revision": row["revision"],
    }
    updated = good(
        await delivery.client.put(url, json=payload, headers=delivery.headers("customer"))
    )
    assert updated["revision"] == 2
    problem(
        await delivery.client.put(url, json=payload, headers=delivery.headers("customer")),
        409,
        "ADDRESS_REVISION_CONFLICT",
    )
    assert good(await delivery.get(url))["label"] == "Office"


async def test_operational_store_selection_and_inactive_coverage(delivery: Fixture):
    d = delivery
    assert (await ops(d, "560099"))["status"] == "UNSUPPORTED_POSTCODE"
    assert (await ops(d))["reason"] == "OPERATING_HOURS_UNCONFIGURED"
    await schedule_and_policy(d, d.secondary)
    assert (await ops(d))["store_id"] == str(d.secondary)
    await schedule_and_policy(d)
    assert (await ops(d))["store_id"] == str(d.store)
    async with d.sessions() as db:
        (await db.get(StoreServiceArea, (d.secondary, d.area))).priority = 10
    assert (await ops(d))["store_id"] == str(d.store)
    async with d.sessions() as db:
        (await db.get(Store, d.store)).is_active = False
    assert (await ops(d))["store_id"] == str(d.secondary)
    async with d.sessions() as db:
        (await db.get(StoreServiceArea, (d.secondary, d.area))).is_active = False
    assert (await ops(d))["status"] == "TEMPORARILY_UNAVAILABLE"
    async with d.sessions() as db:
        (await db.get(ServiceArea, d.area)).is_active = False
    assert (await ops(d))["status"] == "UNSUPPORTED_POSTCODE"


@pytest.mark.parametrize(
    "hours",
    [
        [{"weekday": 0, "opens_at": "08:00", "closes_at": "07:00"}],
        [
            {"weekday": 0, "opens_at": "08:00", "closes_at": "10:00"},
            {"weekday": 0, "opens_at": "09:59", "closes_at": "12:00"},
        ],
        [{"weekday": 7, "opens_at": "00:00", "closes_at": "24:00"}],
    ],
)
async def test_schedule_hours_validation(delivery: Fixture, hours: list[dict]):
    d = delivery
    problem(
        await d.post(d.root() + "/operating-schedules", schedule_body(d, intervals=hours)),
        422,
        "VALIDATION_ERROR",
    )


async def test_operating_hours_use_store_timezone_and_split_midnight(delivery: Fixture):
    d = delivery
    check = datetime(2026, 12, 5, 20, 0, tzinfo=UTC)
    body = {
        "effective_from": "2026-12-05",
        "effective_to": "2026-12-08",
        "expected_revision": 0,
        "reason": "Split overnight staff shift",
        "intervals": [
            {"weekday": 5, "opens_at": "23:00", "closes_at": "24:00"},
            {"weekday": 6, "opens_at": "00:00", "closes_at": "02:00"},
        ],
    }
    good(await d.post(d.root() + "/operating-schedules", body), 201)
    async with d.sessions() as db:
        calendar = await operating_calendar(
            db, d.store, "Asia/Kolkata", check, check + timedelta(hours=1)
        )
        first = calendar.available_intervals(check)[0]
        assert first.starts_at == datetime(2026, 12, 5, 18, 30, tzinfo=UTC)
        assert first.ends_at == datetime(2026, 12, 5, 20, 30, tzinfo=UTC)
    manager = good(await d.get(d.root("manager") + "/operating-schedules", "manager"))
    assert (
        manager["timezone"] == "Asia/Kolkata"
        and manager["items"][0]["intervals"] == body["intervals"]
    )


async def test_closure_overrides_and_cancellation_restores_schedule(delivery: Fixture):
    d = delivery
    await schedule_and_policy(d)
    posted = good(
        await d.post(d.root() + "/closures", period(d, end=d.at + timedelta(hours=2))), 201
    )
    status = await ops(d)
    assert status["reason"] == "STORE_SUSPENDED" and not status["is_open"]
    assert status["has_delivery_capacity"]
    assert datetime.fromisoformat(status["next_operating_window"]["starts_at"]) >= (
        d.at + timedelta(hours=2)
    )
    cancelled = good(
        await d.post(
            d.root() + f"/closures/{posted['id']}/cancel",
            {"expected_revision": 1, "reason": "Operations restored"},
        )
    )
    assert cancelled["status"] == "CANCELLED" and cancelled["revision"] == 2
    assert (await ops(d))["is_open"]


async def test_closed_store_does_not_create_windows(delivery: Fixture):
    d = delivery
    good(await d.post(d.root() + "/operating-schedules", schedule_body(d, intervals=[])), 201)
    good(
        await d.post(
            d.root() + "/capacity-policies",
            period(d)
            | {
                "max_orders": 1,
                "max_item_units": 1,
            },
        ),
        201,
    )
    row = await saved(d)
    response = good(await d.get(f"{ADDRESS}/{row['id']}/delivery-estimate"))
    assert response["status"] == "STORE_CLOSED" and response["delivery_window"] is None
    generated = good(
        await d.post(
            d.root() + "/capacity-windows/generate",
            period(d, end=d.at + timedelta(hours=2), revision=1),
        )
    )
    assert generated["window_count"] == 0


async def test_manager_read_scope_and_admin_mfa(delivery: Fixture):
    d = delivery
    for actor in ("manager", "receiver", "admin-no-mfa"):
        problem(
            await d.post(d.root() + "/operating-schedules", schedule_body(d), actor),
            403,
            "DELIVERY_CONFIGURATION_DENIED",
        )
    problem(
        await d.get(d.root("manager", d.secondary) + "/operating-schedules", "manager"),
        403,
        "STORE_SCOPE_DENIED",
    )
    problem(
        await d.get(d.root("manager") + "/delivery-fee-rules", "receiver"),
        403,
        "STORE_SCOPE_DENIED",
    )
    assert good(await d.get(d.root("manager") + "/delivery-fee-rules", "manager"))["items"] == []


async def test_fee_resolution_effective_boundary_and_history(delivery: Fixture):
    d = delivery
    profile = await tax_profile(d)
    start = d.at - timedelta(hours=1)
    middle = d.at + timedelta(hours=1)
    end = d.at + timedelta(days=2)
    url = d.root() + "/delivery-fee-rules"
    first = good(
        await d.post(url, fee_body(d, profile["id"]) | period(d, start=start, end=middle)), 201
    )
    second = good(
        await d.post(
            url,
            fee_body(d, profile["id"], fee_paise=2750)
            | period(d, start=middle, end=end, revision=1),
        ),
        201,
    )
    async with d.sessions() as db:
        before, _ = await resolve_fee(db, d.store, d.area, middle - timedelta(microseconds=1))
        after, _ = await resolve_fee(db, d.store, d.area, middle)
        expired, reason = await resolve_fee(db, d.store, d.area, end)
        assert (str(before.rule_id), before.fee_paise, before.tax_rate_basis_points) == (
            first["id"],
            2500,
            500,
        )
        assert (str(after.rule_id), after.fee_paise, after.tax_inclusive) == (
            second["id"],
            2750,
            True,
        )
        assert expired is None and reason == "DELIVERY_FEE_UNCONFIGURED"
        assert await db.scalar(select(func.count()).select_from(DeliveryFeeRule)) == 2
    with pytest.raises(DBAPIError, match="immutable"):
        async with d.sessions() as db:
            await db.execute(update(DeliveryFeeRule).values(fee_paise=123))


async def test_fee_rejects_negative_overlap_missing_tax_and_invalid_scope(delivery: Fixture):
    d = delivery
    profile = await tax_profile(d)
    url = d.root() + "/delivery-fee-rules"
    problem(await d.post(url, fee_body(d, profile["id"], fee_paise=-1)), 422, "VALIDATION_ERROR")
    problem(await d.post(url, fee_body(d, str(uuid4()))), 422, "DELIVERY_TAX_PROFILE_MISSING")
    problem(
        await d.post(url, fee_body(d, profile["id"], service_area_id=str(uuid4()))),
        422,
        "STORE_SERVICE_AREA_INVALID",
    )
    good(await d.post(url, fee_body(d, profile["id"])), 201)
    problem(
        await d.post(url, fee_body(d, profile["id"], expected_revision=1)),
        409,
        "DELIVERY_FEE_PERIOD_OVERLAP",
    )


@pytest.mark.parametrize(
    "changes",
    [
        {"max_orders": 0},
        {"max_item_units": -1},
        {"window_minutes": 0},
        {"window_minutes": 241},
        {"starts_at": "2022-01-02T00:00:00"},
    ],
)
async def test_capacity_policy_input_bounds(delivery: Fixture, changes: dict):
    problem(
        await delivery.post(
            delivery.root() + "/capacity-policies",
            period(delivery)
            | {
                "max_orders": 2,
                "max_item_units": 10,
                **changes,
            },
        ),
        422,
        "VALIDATION_ERROR",
    )


async def test_windows_are_idempotent_concurrency_safe_and_audited(delivery: Fixture):
    d = delivery
    await schedule_and_policy(d)
    body = period(d, end=d.at + timedelta(hours=2), revision=1)
    url = d.root() + "/capacity-windows/generate"
    key = uuid4()
    first, concurrent = await gather(d.post(url, body, key=key), d.post(url, body))
    assert good(first) == good(concurrent) == good(await d.post(url, body, key=key))
    count = first.json()["window_count"]
    assert count >= 4
    assert good(await d.get(d.root("manager") + "/capacity-windows", "manager"))["items"]
    async with d.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CapacityWindow)) == count
        events = (
            await db.scalars(
                select(AuditEvent).where(
                    AuditEvent.action == "delivery_capacity.windows.generate",
                )
            )
        ).all()
        assert len(events) == 2
        assert {event.actor_user_id for event in events} == {d.actors["admin"]}
        assert {event.facts["created_count"] for event in events} == {"0", str(count)}


async def test_earliest_window_skips_full_or_suspended_windows_and_estimate_is_read_only(
    delivery: Fixture,
):
    d = delivery
    await schedule_and_policy(d)
    profile = await tax_profile(d)
    good(await d.post(d.root() + "/delivery-fee-rules", fee_body(d, profile["id"])), 201)
    await d.post(
        d.root() + "/capacity-windows/generate",
        period(d, end=d.at + timedelta(hours=2), revision=1),
    )
    async with d.sessions() as db:
        rows = list(await db.scalars(select(CapacityWindow).order_by(CapacityWindow.starts_at)))
        rows[0].held_orders = rows[0].max_orders
        rows[1].committed_item_units = 9
        rows[2].status = "SUSPENDED"
        expected = str(rows[3].id)
        count = len(rows)
    row = await saved(d)
    estimate = good(await d.get(f"{ADDRESS}/{row['id']}/delivery-estimate", item_units=2))
    assert estimate["advisory"] and estimate["fee"]["fee_paise"] == 2500
    assert estimate["delivery_window"]["window_id"] == expected
    no_capacity = good(await d.get(f"{ADDRESS}/{row['id']}/delivery-estimate", item_units=11))
    assert no_capacity["status"] == "NO_CAPACITY" and no_capacity["delivery_window"] is None
    async with d.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CapacityWindow)) == count
        assert await db.scalar(select(func.sum(CapacityWindow.held_orders))) == 2
        assert await db.scalar(select(func.sum(CapacityWindow.committed_item_units))) == 9


@pytest.mark.parametrize(
    "patch",
    [
        {"held_orders": -1},
        {"held_orders": 1, "committed_orders": 2},
        {"committed_item_units": 8, "consumed_item_units": 3},
        {"consumed_item_units": -1},
    ],
)
async def test_database_rejects_invalid_capacity_counters(delivery: Fixture, patch: dict):
    d = delivery
    await schedule_and_policy(d)
    good(
        await d.post(
            d.root() + "/capacity-windows/generate",
            period(d, end=d.at + timedelta(hours=2), revision=1),
        )
    )
    with pytest.raises(IntegrityError):
        async with d.sessions() as db:
            await db.execute(update(CapacityWindow).values(**patch))


async def test_window_generation_excludes_closure_and_preserves_committed_windows(
    delivery: Fixture,
):
    d = delivery
    await schedule_and_policy(d)
    end = d.at + timedelta(hours=3)
    good(await d.post(d.root() + "/capacity-windows/generate", period(d, end=end, revision=1)))
    async with d.sessions() as db:
        window = await db.scalar(select(CapacityWindow).order_by(CapacityWindow.starts_at).limit(1))
        window.committed_orders = 1
        window.committed_item_units = 4
        identity, policy, start, finish = (
            window.id,
            window.policy_id,
            window.starts_at,
            window.ends_at,
        )
    good(await d.post(d.root() + "/closures", period(d, start=start, end=finish)), 201)
    problem(
        await d.post(
            d.root() + "/capacity-policies",
            period(d, revision=1)
            | {
                "max_orders": 1,
                "max_item_units": 1,
            },
        ),
        409,
        "CAPACITY_POLICY_PERIOD_OVERLAP",
    )
    new_start = d.at + timedelta(days=10)
    good(
        await d.post(
            d.root() + "/capacity-policies",
            period(d, start=new_start, end=new_start + timedelta(days=1), revision=1)
            | {
                "max_orders": 1,
                "max_item_units": 1,
            },
        ),
        201,
    )
    async with d.sessions() as db:
        availability = await capacity_availability(db, d.store, "Asia/Kolkata", d.at, end)
        assert all(candidate.span.starts_at != start for candidate in availability.windows)
        stored = await db.get(CapacityWindow, identity)
        assert (stored.policy_id, stored.committed_orders, stored.committed_item_units) == (
            policy,
            1,
            4,
        )


async def test_generation_inside_closure_rolls_back_and_excludes_invalid_windows(delivery: Fixture):
    d = delivery
    await schedule_and_policy(d)
    good(await d.post(d.root() + "/closures", period(d, end=d.at + timedelta(hours=1))), 201)
    body = EffectiveConfig.model_validate(period(d, end=d.at + timedelta(hours=3), revision=1))
    with pytest.raises(RuntimeError, match="rollback"):
        async with d.sessions() as db:
            generated = await generate_windows(
                db, d.store, d.actors["admin"], uuid4(), body, now=d.at
            )
            assert all(row.starts_at >= d.at + timedelta(hours=1) for row in generated)
            assert generated
            raise RuntimeError("forced rollback")
    async with d.sessions() as db:
        assert await db.scalar(select(func.count()).select_from(CapacityWindow)) == 0
        assert (
            await db.scalar(
                select(func.count())
                .select_from(AuditEvent)
                .where(
                    AuditEvent.action == "delivery_capacity.windows.generate",
                )
            )
            == 0
        )


async def test_configuration_audit_idempotency_and_failed_request_rollback(delivery: Fixture):
    d = delivery
    key = uuid4()
    url = d.root() + "/operating-schedules"
    body = schedule_body(d)
    first = good(await d.post(url, body, key=key), 201)
    assert first == good(await d.post(url, body, key=key), 201)
    problem(await d.post(url, body | {"reason": "Changed"}, key=key), 409, "IDEMPOTENCY_CONFLICT")
    problem(await d.post(url, body | {"expected_revision": 1}), 409, "SCHEDULE_PERIOD_OVERLAP")
    async with d.sessions() as db:
        event = await db.scalar(select(AuditEvent).where(AuditEvent.request_id == key))
        assert event.actor_user_id == d.actors["admin"] and event.store_id == d.store
        assert await db.scalar(select(func.count()).select_from(StoreClosure)) == 0


async def test_database_prevents_direct_duplicate_and_overlapping_windows(delivery: Fixture):
    d = delivery
    await schedule_and_policy(d)
    good(
        await d.post(
            d.root() + "/capacity-windows/generate",
            period(d, end=d.at + timedelta(hours=2), revision=1),
        )
    )
    for displacement in (0, 1):
        with pytest.raises(IntegrityError):
            async with d.sessions() as db:
                await db.execute(
                    text("""
                    INSERT INTO capacity_windows
                        (id, policy_id, store_id, starts_at, ends_at, max_orders, max_item_units)
                    SELECT :id, policy_id, store_id, starts_at + make_interval(mins => :offset),
                        ends_at + make_interval(mins => :offset), max_orders, max_item_units
                    FROM capacity_windows ORDER BY starts_at LIMIT 1
                """),
                    {"id": uuid4(), "offset": displacement},
                )
    with pytest.raises(DBAPIError, match="policy and bounds are immutable"):
        async with d.sessions() as db:
            await db.execute(
                update(CapacityWindow).values(
                    starts_at=CapacityWindow.starts_at + timedelta(minutes=1),
                )
            )


async def test_upgrade_with_existing_store_coverage_and_customer_records(delivery: Fixture):
    d = delivery

    def check(connection: Connection) -> None:
        with historical_schema(
            connection, "0010_inventory_integrity", "store_service_areas", "customer_profiles"
        ) as config:
            reference = {
                "store": d.store,
                "area": d.area,
                "customer": d.actors["customer"],
            }
            command.upgrade(config, "head")
            assert (
                connection.scalar(
                    text(
                        "SELECT priority FROM store_service_areas WHERE store_id = :store"
                        " AND service_area_id = :area"
                    ),
                    reference,
                )
                == 10
            )
            assert (
                connection.scalar(
                    text("SELECT phone_e164 FROM customer_profiles WHERE user_id = :customer"),
                    reference,
                )
                == "+919810000001"
            )
            command.check(config)

    async with d.sessions() as db:
        await (await db.connection()).run_sync(check)
    assert (await saved(d))["revision"] == 1


def test_effective_periods_normalize_equivalent_timezones():
    rule = EffectiveConfig(
        starts_at="2026-12-05T08:00:00+05:30",
        ends_at="2026-12-05T08:30:00+05:30",
        expected_revision=0,
        reason="Store-local configuration",
    )
    assert rule.starts_at == datetime(2026, 12, 5, 2, 30, tzinfo=UTC)
    assert rule.starts_at.tzinfo is UTC and rule.ends_at.tzinfo is UTC

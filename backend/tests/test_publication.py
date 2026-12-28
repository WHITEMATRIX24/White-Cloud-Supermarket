from asyncio import gather
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from io import BytesIO
from uuid import UUID, uuid4

import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from sqlalchemy import func, select, text, update
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.main import app
from app.modules.audit.models import AuditEvent
from app.modules.authenticity.models import LotAuthenticityDecision
from app.modules.catalogue.models import (
    Category,
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
    Supplier,
)
from app.modules.catalogue.publication_models import (
    CategoryPublicationPolicy,
    ProductDataDecision,
    ProductVersionContributor,
)
from app.modules.catalogue.router import get_staff_actor
from app.modules.identity.assignments import grant_role, revoke_role
from app.modules.identity.authorization import ActorContext, RoleCode
from app.modules.identity.models import User
from app.modules.ingestion import evidence as evidence_service
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.inventory.models import Bin, Lot, StockMovement, StoreInventory
from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission, post_receipt
from app.modules.platform.models import LegalEntity, Store
from app.modules.taxation.models import TaxClassification

Sessions = Callable[[], AbstractAsyncContextManager[AsyncSession]]


@dataclass
class Scenario:
    client: AsyncClient
    store: UUID
    other_store: UUID
    sku: UUID
    version: UUID
    lot: UUID
    category: UUID
    supplier: UUID
    bin_id: UUID
    receiver: UUID
    receiver_grant: UUID
    maker: UUID
    checker: UUID
    admin: UUID
    evidence: dict[str, UUID]
    actor: UUID

    async def command(self, path: str, body: dict, key: UUID | None = None):
        return await self.client.post(
            f"/v1{path}",
            json={
                "store_id": str(self.store),
                "reason": "Witnessed physical review",
                **body,
            },
            headers={"Idempotency-Key": str(key or uuid4())},
        )

    def approval_body(self) -> dict:
        return {
            "expected_decision_id": None,
            "evidence_ids": [
                str(self.evidence["LABEL"]),
                str(self.evidence["PRODUCT_IMAGE"]),
            ],
        }

    async def verify_product(self):
        return await self.command(
            f"/manager/products/{self.version}/authenticity/verify",
            {
                "expected_decision_id": None,
                "evidence_ids": [str(self.evidence["PRODUCT"])],
            },
        )

    async def lot_action(self, action: str, previous: str | None = None, key: UUID | None = None):
        return await self.command(
            f"/manager/lots/{self.lot}/{action}",
            {
                "expected_decision_id": previous,
                "evidence_ids": [str(self.evidence["LOT"])],
            },
            key,
        )

    async def approve(self):
        return await self.command(
            f"/manager/products/{self.version}/approval/approve", self.approval_body()
        )

    async def public(self):
        return await self.client.get("/v1/catalogue", params={"store_id": str(self.store)})

    def price_body(self) -> dict:
        now = datetime.now(UTC)
        return {
            "price_paise": 4500,
            "expected_revision": 0,
            "starts_at": (now - timedelta(minutes=1)).isoformat(),
            "ends_at": (now + timedelta(days=1)).isoformat(),
        }


@pytest.fixture
async def scenario(concurrent_sessions: Sessions) -> AsyncIterator[Scenario]:
    async with concurrent_sessions() as db:
        entity = LegalEntity(code="WC", legal_name="White Cloud")
        category = Category(code="CAT", name="Household")
        supplier = Supplier(code="SUP", name="Fixture supplier")
        tax = TaxClassification(code="TEST", description="Test classification")
        receiver, maker, checker, admin = [User(account_type="STAFF") for _ in range(4)]
        db.add_all([entity, category, supplier, tax, receiver, maker, checker, admin])
        await db.flush()
        store = Store(code="STORE", name="First", legal_entity_id=entity.id)
        other = Store(code="OTHER", name="Other", legal_entity_id=entity.id)
        product = Product(created_by=maker.id)
        db.add_all([store, other, product])
        await db.flush()
        sku = Sku(product_id=product.id, sku_code="CLEANER")
        bin_record = Bin(store_id=store.id, code="PENDING")
        db.add_all([sku, bin_record])
        await db.flush()
        label = ProductLabelVersion(
            sku_id=sku.id,
            version=1,
            is_packaged_food=False,
            created_by=maker.id,
            declarations={"manufacturer": {"state": "CAPTURED", "value": "Fixture maker"}},
        )
        db.add(label)
        await db.flush()
        version = ProductVersion(
            sku_id=sku.id,
            label_version_id=label.id,
            version=1,
            name="Cleaner",
            brand="Fixture",
            category_id=category.id,
            tax_classification_id=tax.id,
            net_quantity=Decimal("250"),
            quantity_unit="ml",
            mrp_paise=5000,
            created_by=maker.id,
        )
        db.add_all(
            [
                version,
                CategoryPublicationPolicy(
                    category_id=category.id,
                    min_shelf_life_days=3,
                    expiry_required=True,
                    declarations={},
                ),
            ]
        )
        db.add_all(
            EvidenceObject(
                store_id=store.id,
                uploaded_by=receiver.id,
                category=kind,
                object_key=f"private/{uuid4()}",
                content_type="image/jpeg",
                size_bytes=12,
                checksum_sha256="a" * 64,
            )
            for kind in ("LABEL", "PRODUCT_IMAGE", "PRODUCT", "LOT")
        )
        await db.flush()
        evidence = {
            kind: object_id
            for kind, object_id in await db.execute(
                select(EvidenceObject.category, EvidenceObject.id)
            )
        }
        grant = await grant_role(
            db, user_id=receiver.id, role=RoleCode.RECEIVER, store_id=store.id, request_id=uuid4()
        )
        for manager in (maker, checker):
            await grant_role(
                db, user_id=manager.id, role=RoleCode.MANAGER, store_id=store.id, request_id=uuid4()
            )
        await grant_role(db, user_id=admin.id, role=RoleCode.SUPER_ADMIN, request_id=uuid4())
        receipt = await post_receipt(
            db,
            ActorContext(receiver.id),
            ReceiptSubmission(
                store_id=store.id,
                supplier_id=supplier.id,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=version.id,
                        bin_id=bin_record.id,
                        batch_no="B1",
                        expires_on=date.today() + timedelta(days=30),
                        pack_mrp_paise=5000,
                        quantity=12,
                    )
                ],
            ),
        )
        ids = (
            store.id,
            other.id,
            sku.id,
            version.id,
            receipt.lot_ids[0],
            category.id,
            supplier.id,
            bin_record.id,
            receiver.id,
            grant.id,
            maker.id,
            checker.id,
            admin.id,
        )

    async def override_db():
        async with concurrent_sessions() as session:
            yield session

    async def override_actor():
        return ActorContext(data.actor, mfa_verified=True)

    app.dependency_overrides[get_db_session] = override_db
    app.dependency_overrides[get_staff_actor] = override_actor
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            data = Scenario(client, *ids, evidence, ids[-2])
            yield data
    finally:
        app.dependency_overrides.pop(get_db_session)
        app.dependency_overrides.pop(get_staff_actor)


def assert_problem(response, status: int, code: str) -> None:
    assert response.status_code == status, response.text
    assert response.json()["detail"]["code"] == code


async def prepare_product(scenario: Scenario) -> None:
    assert (await scenario.approve()).status_code == 200
    assert (await scenario.verify_product()).status_code == 200


async def test_maker_checker_scope_and_revision_history(
    scenario: Scenario, concurrent_sessions: Sessions
) -> None:
    scenario.actor = scenario.receiver
    assert_problem(await scenario.approve(), 403, "STORE_SCOPE_DENIED")
    scenario.actor = scenario.maker
    assert_problem(await scenario.approve(), 403, "MAKER_CHECKER_VIOLATION")
    scenario.actor = scenario.checker
    assert_problem(
        await scenario.command(
            f"/manager/products/{scenario.version}/approval/approve",
            scenario.approval_body() | {"store_id": str(scenario.other_store)},
        ),
        403,
        "STORE_SCOPE_DENIED",
    )

    revision = await scenario.command(
        f"/staff/catalogue/versions/{scenario.version}/revisions",
        {
            "content": {"name": "New label", "brand": "Fixture"},
        },
    )
    assert revision.status_code == 200, revision.text
    version_id = revision.json()["product_version_id"]
    scenario.actor = scenario.maker
    assert_problem(
        await scenario.command(
            f"/manager/products/{version_id}/approval/approve", scenario.approval_body()
        ),
        403,
        "MAKER_CHECKER_VIOLATION",
    )
    async with concurrent_sessions() as db:
        # Record a second material contributor, distinct from the revision author.
        db.add(
            ProductVersionContributor(product_version_id=UUID(version_id), user_id=scenario.admin)
        )
    scenario.actor = scenario.admin
    assert_problem(
        await scenario.command(
            f"/manager/products/{version_id}/approval/approve", scenario.approval_body()
        ),
        403,
        "MAKER_CHECKER_VIOLATION",
    )
    scenario.actor = scenario.checker
    accepted = await scenario.approve()
    assert accepted.status_code == 200, accepted.text
    async with concurrent_sessions() as db:
        entry = await db.scalar(select(ProductDataDecision))
        assert entry.actor_user_id == scenario.checker
        event = await db.scalar(
            select(AuditEvent).where(AuditEvent.action == "catalogue.product_data")
        )
        assert event.actor_user_id == scenario.checker and event.request_id == entry.request_id


async def test_receiver_cannot_verify_after_role_change(
    scenario: Scenario, concurrent_sessions: Sessions
) -> None:
    async with concurrent_sessions() as db:
        await revoke_role(db, scenario.receiver_grant)
        await grant_role(
            db,
            user_id=scenario.receiver,
            role=RoleCode.MANAGER,
            store_id=scenario.store,
            request_id=uuid4(),
        )
    scenario.actor = scenario.receiver
    assert_problem(await scenario.lot_action("verify"), 403, "MAKER_CHECKER_VIOLATION")


async def test_publication_requires_each_gate_and_excludes_quarantined_stock(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    assert (await scenario.public()).json()["items"] == []
    prices = f"/manager/prices/{scenario.version}"
    assert_problem(
        await scenario.command(prices, scenario.price_body() | {"price_paise": 5001}),
        422,
        "PRICE_EXCEEDS_MRP",
    )
    price = await scenario.command(prices, scenario.price_body())
    assert price.status_code == 200, price.text
    assert_problem(
        await scenario.command(prices, scenario.price_body() | {"expected_revision": 1}),
        409,
        "PRICE_INTERVAL_OVERLAP",
    )
    enable = f"/manager/listings/{scenario.version}/enable"
    blocked = await scenario.command(enable, {"expected_revision": 1})
    assert_problem(blocked, 409, "PUBLICATION_INELIGIBLE")
    assert "VERSION_UNAPPROVED" in blocked.json()["detail"]["reasons"]
    await prepare_product(scenario)
    assert_problem(await scenario.lot_action("release"), 409, "LOT_UNVERIFIED")
    verified = await scenario.lot_action("verify")
    assert verified.status_code == 200, verified.text
    released = await scenario.lot_action("release", verified.json()["decision_id"])
    assert released.status_code == 200, released.text
    assert (await scenario.public()).json()["items"] == []
    enabled = await scenario.command(enable, {"expected_revision": 1})
    assert enabled.status_code == 200, enabled.text
    page = await scenario.public()
    assert page.status_code == 200, page.text
    (item,) = page.json()["items"]
    assert item["available"] == 12 and item["price_paise"] == 4500
    async with concurrent_sessions() as db:
        parent = Category(code="ESSENTIALS", name="Household essentials")
        hidden = Category(code="EMPTY-CATEGORY", name="Without eligible listings")
        db.add_all([parent, hidden])
        await db.flush()
        parent_id, hidden_id = parent.id, hidden.id
        child = await db.get(Category, scenario.category)
        child.parent_id = parent_id
    category_params = {"store_id": str(scenario.store)}
    taxonomy = "/v1/catalogue/categories"
    categories = (await scenario.client.get(taxonomy, params=category_params)).json()
    assert {row["id"] for row in categories} == {str(parent_id), str(scenario.category)}
    assert next(row for row in categories if row["id"] == str(scenario.category))[
        "parent_id"
    ] == str(parent_id)
    for search, category, expected in (
        ("CleAnEr", parent_id, [item]),
        ("%", parent_id, []),
        ("Cleaner", hidden_id, []),
    ):
        filtered = await scenario.client.get(
            "/v1/catalogue", params=category_params | {"q": search, "category_id": str(category)}
        )
        assert filtered.status_code == 200, filtered.text
        assert filtered.json()["items"] == expected
    assert "evidence" not in page.text and "risk" not in page.text and "private/" not in page.text
    detail = f"/v1/catalogue/products/{scenario.sku}"
    assert (
        await scenario.client.get(detail, params={"store_id": str(scenario.store)})
    ).json() == item

    async with concurrent_sessions() as db:
        await db.execute(update(Lot).values(reserved=12))
        await db.execute(update(StoreInventory).values(reserved=12))
    assert (await scenario.public()).json()["items"] == []
    assert (await scenario.client.get(taxonomy, params=category_params)).json() == []
    assert_problem(
        await scenario.lot_action("hold", released.json()["decision_id"]),
        409,
        "STOCK_RECONCILIATION_REQUIRED",
    )
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(LotAuthenticityDecision)) == 2
        assert await db.scalar(select(Lot.sellable_on_hand)) == 12
        await db.execute(update(Lot).values(reserved=0))
        await db.execute(update(StoreInventory).values(reserved=0))

    held = await scenario.lot_action("hold", released.json()["decision_id"])
    assert held.status_code == 200 and held.json()["moved_quantity"] == 12
    assert (await scenario.public()).json()["items"] == []
    assert (
        await scenario.client.get(detail, params={"store_id": str(scenario.store)})
    ).status_code == 404
    async with concurrent_sessions() as db:
        lot = await db.get(Lot, scenario.lot)
        totals = await db.get(StoreInventory, (scenario.store, scenario.sku))
        assert (lot.physical_on_hand, lot.sellable_on_hand, lot.blocked_on_hand) == (12, 0, 12)
        assert (totals.physical_on_hand, totals.sellable_on_hand, totals.blocked_on_hand) == (
            12,
            0,
            12,
        )


async def test_concurrent_release_and_replays_move_stock_once(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    await prepare_product(scenario)
    previous = (await scenario.lot_action("verify")).json()["decision_id"]
    keys = [uuid4(), uuid4()]
    results = await gather(*(scenario.lot_action("release", previous, key) for key in keys))
    assert sorted(response.status_code for response in results) == [200, 409]
    winner = next(index for index, result in enumerate(results) if result.status_code == 200)
    replay = await scenario.lot_action("release", previous, keys[winner])
    assert replay.json() == results[winner].json()
    assert_problem(await scenario.lot_action("release", previous), 409, "REVISION_CONFLICT")
    async with concurrent_sessions() as db:
        lot = await db.get(Lot, scenario.lot)
        totals = await db.get(StoreInventory, (scenario.store, scenario.sku))
        for balances in (lot, totals):
            assert (
                balances.physical_on_hand,
                balances.sellable_on_hand,
                balances.blocked_on_hand,
            ) == (12, 12, 0)
        movement = await db.scalar(
            select(StockMovement).where(StockMovement.kind == "QUARANTINE_RELEASE")
        )
        assert (movement.physical_delta, movement.sellable_delta, movement.blocked_delta) == (
            0,
            12,
            -12,
        )
        with pytest.raises(DBAPIError, match="Stock movements are append-only"):
            async with db.begin_nested():
                await db.execute(text("UPDATE stock_movements SET reason = 'modified'"))


@pytest.mark.parametrize("cause", ["label", "expiry"])
async def test_ineligible_lot_never_moves(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    cause: str,
) -> None:
    await prepare_product(scenario)
    previous = (await scenario.lot_action("verify")).json()["decision_id"]
    async with concurrent_sessions() as db:
        if cause == "expiry":
            await db.execute(update(Lot).values(expires_on=date.today() - timedelta(days=1)))
        else:
            label = ProductLabelVersion(
                sku_id=scenario.sku,
                version=2,
                is_packaged_food=False,
                created_by=scenario.maker,
                declarations={},
            )
            db.add(label)
            await db.flush()
            await db.execute(update(Lot).values(label_version_id=label.id))
    blocked = await scenario.lot_action("release", previous)
    assert_problem(blocked, 409, "LOT_INELIGIBLE")
    assert ("LOT_LABEL_MISMATCH" if cause == "label" else "LOT_SHELF_LIFE") in blocked.json()[
        "detail"
    ]["reasons"]
    async with concurrent_sessions() as db:
        assert await db.scalar(select(Lot.blocked_on_hand)) == 12
        assert await db.scalar(select(func.count()).select_from(StockMovement)) == 1


async def test_missing_required_label_blocks_approval(
    scenario: Scenario, concurrent_sessions: Sessions
) -> None:
    async with concurrent_sessions() as db:
        policy = await db.get(CategoryPublicationPolicy, scenario.category)
        policy.declarations = {"storage_instructions": ["CAPTURED"]}
    blocked = await scenario.approve()
    assert_problem(blocked, 409, "PRODUCT_DATA_INELIGIBLE")
    assert "LABEL_FIELDS_MISSING" in blocked.json()["detail"]["reasons"]


async def test_product_hold_rolls_back_earlier_lot_moves_when_later_lot_is_reserved(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    assert (await scenario.approve()).status_code == 200
    verification = await scenario.verify_product()
    assert verification.status_code == 200
    original = scenario.lot
    async with concurrent_sessions() as db:
        receipt = await post_receipt(
            db,
            ActorContext(scenario.receiver),
            ReceiptSubmission(
                store_id=scenario.store,
                supplier_id=scenario.supplier,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=scenario.version,
                        bin_id=scenario.bin_id,
                        batch_no="B2",
                        expires_on=date.today() + timedelta(days=30),
                        pack_mrp_paise=5000,
                        quantity=8,
                    )
                ],
            ),
        )
        second = receipt.lot_ids[0]
    for lot_id in (original, second):
        scenario.lot = lot_id
        confirmed = await scenario.lot_action("verify")
        assert confirmed.status_code == 200
        assert (
            await scenario.lot_action("release", confirmed.json()["decision_id"])
        ).status_code == 200
    async with concurrent_sessions() as db:
        await db.execute(update(Lot).where(Lot.id == max(original, second)).values(reserved=1))
        await db.execute(update(StoreInventory).values(reserved=1))

    held = await scenario.command(
        f"/manager/products/{scenario.version}/authenticity/hold",
        {
            "expected_decision_id": verification.json()["decision_id"],
            "evidence_ids": [str(scenario.evidence["PRODUCT"])],
            "risk_reasons": ["Supplier recall"],
        },
    )
    assert_problem(held, 409, "STOCK_RECONCILIATION_REQUIRED")
    async with concurrent_sessions() as db:
        assert set(await db.scalars(select(Lot.status))) == {"LIVE"}
        assert await db.scalar(select(StoreInventory.sellable_on_hand)) == 20
        assert (
            await db.scalar(
                select(func.count())
                .select_from(StockMovement)
                .where(StockMovement.kind == "QUARANTINE_HOLD")
            )
            == 0
        )


async def test_private_evidence_upload_replay_and_access(
    scenario: Scenario,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    objects: dict[str, bytes] = {}

    def put(key: str, content_type: str, data: bytes) -> None:
        assert key.startswith(f"private/evidence/{scenario.store}/")
        assert content_type == "image/png"
        assert key not in objects
        objects[key] = data

    monkeypatch.setattr(evidence_service, "_private_put", put)
    monkeypatch.setattr(evidence_service, "_get_object", objects.__getitem__)
    png = BytesIO()
    Image.new("RGB", (2, 2)).save(png, format="PNG")
    payload = png.getvalue()
    scenario.actor = scenario.receiver
    upload = dict(
        data={"store_id": str(scenario.store), "category": "LABEL"},
        files={"file": ("label.png", payload, "image/png")},
        headers={"Idempotency-Key": str(uuid4())},
    )
    result = await scenario.client.post("/v1/staff/ingestion/evidence", **upload)
    assert result.status_code == 200, result.text
    identical = await scenario.client.post("/v1/staff/ingestion/evidence", **upload)
    assert identical.json() == result.json() and len(objects) == 1
    assert "private/" not in result.text
    path = f"/v1/staff/ingestion/evidence/{result.json()['evidence_id']}"
    image = await scenario.client.get(path, params={"store_id": str(scenario.store)})
    assert image.content == payload and image.headers["Cache-Control"] == "private, no-store"
    scenario.actor = scenario.checker
    assert (
        await scenario.client.get(path, params={"store_id": str(scenario.store)})
    ).status_code == 200
    assert_problem(
        await scenario.client.get(path, params={"store_id": str(scenario.other_store)}),
        403,
        "STORE_SCOPE_DENIED",
    )
    scenario.actor = scenario.admin
    assert_problem(
        await scenario.client.get(path, params={"store_id": str(scenario.other_store)}),
        404,
        "EVIDENCE_NOT_FOUND",
    )


async def test_risk_hold_requires_fresh_verification_and_policy_can_tighten(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    scenario.actor = scenario.admin
    rule_path = f"/v1/admin/categories/{scenario.category}/publication-policy"
    policy = {
        "reason": "Reviewed documentation",
        "expected_revision": 1,
        "min_shelf_life_days": 3,
        "expiry_required": True,
        "declarations": {"storage_instructions": ["CAPTURED"]},
    }

    def request_headers():
        return {"Idempotency-Key": str(uuid4())}

    changed = await scenario.client.put(rule_path, json=policy, headers=request_headers())
    assert changed.json() == {"category_id": str(scenario.category), "revision": 2}
    scenario.actor = scenario.checker
    assert_problem(await scenario.approve(), 409, "PRODUCT_DATA_INELIGIBLE")
    assert_problem(
        await scenario.client.put(rule_path, json=policy, headers=request_headers()),
        403,
        "POLICY_SCOPE_DENIED",
    )
    assert_problem(
        await scenario.command(
            f"/manager/lots/{scenario.lot}/verify",
            {
                "expected_decision_id": None,
                "evidence_ids": [str(scenario.evidence["LOT"])],
                "risk_reasons": ["Damaged seal"],
            },
        ),
        409,
        "UNRESOLVED_RISK",
    )
    hold = await scenario.lot_action("hold")
    assert hold.status_code == 200, hold.text
    assert_problem(
        await scenario.lot_action("verify", hold.json()["decision_id"]),
        422,
        "FRESH_VERIFICATION_EVIDENCE_REQUIRED",
    )
    async with concurrent_sessions() as db:
        new = EvidenceObject(
            store_id=scenario.store,
            uploaded_by=scenario.checker,
            category="LOT",
            object_key=f"private/{uuid4()}",
            content_type="image/jpeg",
            size_bytes=12,
            checksum_sha256="b" * 64,
        )
        db.add(new)
        await db.flush()
        scenario.evidence["LOT"] = new.id
    assert (await scenario.lot_action("verify", hold.json()["decision_id"])).status_code == 200


@pytest.mark.parametrize("cause", ["DAMAGE", "EXPIRY", "OTHER"])
async def test_authenticity_verification_does_not_clear_physical_disposition_holds(
    scenario: Scenario,
    concurrent_sessions: Sessions,
    cause: str,
) -> None:
    await prepare_product(scenario)
    held = await scenario.command(
        f"/manager/lots/{scenario.lot}/hold",
        {
            "expected_decision_id": None,
            "evidence_ids": [str(scenario.evidence["LOT"])],
            "hold_cause": cause,
        },
    )
    assert held.status_code == 200, held.text
    async with concurrent_sessions() as db:
        fresh = EvidenceObject(
            store_id=scenario.store,
            uploaded_by=scenario.checker,
            category="LOT",
            object_key=f"disposition/{uuid4()}",
            content_type="image/png",
            size_bytes=12,
            checksum_sha256="d" * 64,
        )
        db.add(fresh)
        await db.flush()
        scenario.evidence["LOT"] = fresh.id
    verified = await scenario.lot_action("verify", held.json()["decision_id"])
    assert verified.status_code == 200, verified.text
    released = await scenario.lot_action("release", verified.json()["decision_id"])
    assert_problem(released, 409, "LOT_DISPOSITION_REQUIRED")
    assert released.json()["detail"]["reasons"] == [cause]
    async with concurrent_sessions() as db:
        lot = await db.get(Lot, scenario.lot)
        assert (lot.status, lot.blocked_cause, lot.blocked_on_hand, lot.sellable_on_hand) == (
            "HELD",
            cause,
            12,
            0,
        )
        assert await db.scalar(select(func.count()).select_from(StockMovement)) == 1


async def test_hold_with_picked_stock_remains_fail_closed(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    await prepare_product(scenario)
    verified = await scenario.lot_action("verify")
    released = await scenario.lot_action("release", verified.json()["decision_id"])
    assert released.status_code == 200
    async with concurrent_sessions() as db:
        await db.execute(update(Lot).values(sellable_on_hand=11, picked_for_orders=1))
        await db.execute(update(StoreInventory).values(sellable_on_hand=11, picked_for_orders=1))
    assert_problem(
        await scenario.lot_action("hold", released.json()["decision_id"]),
        409,
        "STOCK_RECONCILIATION_REQUIRED",
    )
    async with concurrent_sessions() as db:
        assert await db.scalar(select(Lot.picked_for_orders)) == 1
        assert await db.scalar(select(func.count()).select_from(LotAuthenticityDecision)) == 2

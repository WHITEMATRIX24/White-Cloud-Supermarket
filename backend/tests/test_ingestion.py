from asyncio import gather, sleep
from collections.abc import AsyncIterator, Callable
from contextlib import AbstractAsyncContextManager
from dataclasses import dataclass, field
from decimal import Decimal
from io import BytesIO
from uuid import UUID, uuid4

import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from pydantic import ValidationError
from pypdf import PdfWriter
from sqlalchemy import func, select, text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import ProviderSettings
from app.core.problems import CommandProblem
from app.db.session import get_db_session
from app.main import app
from app.modules.audit.models import AuditEvent
from app.modules.authenticity.models import ProductAuthenticityDecision
from app.modules.catalogue.combo_recipes import RecipeCreate, RecipeEdit
from app.modules.catalogue.models import (
    Category,
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
    SkuBarcode,
    Supplier,
)
from app.modules.catalogue.publication_models import ProductDataDecision, ProductVersionContributor
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import ActorContext, RoleCode
from app.modules.identity.models import User
from app.modules.identity.router import get_staff_actor
from app.modules.ingestion import router as ingestion_router
from app.modules.ingestion.drafts import trust
from app.modules.ingestion.evidence import EvidenceCategory, evidence_digest, make_bundle
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.ingestion.fields import SuggestedField
from app.modules.ingestion.models import BarcodeLookup, Draft, SupplierCatalogueEntry
from app.modules.ingestion.providers import (
    ProviderError,
    ProviderReply,
    get_barcode_providers,
    get_label_extractor,
    result,
)
from app.modules.ingestion.suppliers import ReceiptReferenceStatus, receipt_reference_status
from app.modules.inventory.models import Lot, StockMovement, StoreInventory
from app.modules.platform.models import LegalEntity, Store

PREFIX = "/v1/staff/ingestion"
GTIN = "036000291452"
CANONICAL = "00036000291452"
Sessions = Callable[[], AbstractAsyncContextManager[AsyncSession]]


@dataclass
class FakeProvider:
    config: ProviderSettings
    mode: str
    reply: ProviderReply | None = None
    calls: int = 0

    async def fetch(self, scheme: str, barcode: str) -> ProviderReply | None:
        assert (scheme, barcode) == ("GTIN", CANONICAL)
        self.calls += 1
        if self.mode == "timeout":
            await sleep(0.1)
        if self.mode == "error":
            raise ProviderError
        return self.reply


class FakeExtractor:
    name = "fixture-extractor"

    async def extract(self, content: bytes, content_type: str) -> list[SuggestedField]:
        assert content == b"fixture" and content_type == "image/png"
        return [
            SuggestedField(field="expiry_printed", value="02/03/27", confidence=31),
            SuggestedField(field="brand", value="OCR guess", confidence=70),
        ]


@dataclass
class Data:
    client: AsyncClient
    store: UUID
    other: UUID
    receiver: UUID
    manager: UUID
    picker: UUID
    evidence: UUID
    other_evidence: UUID
    supplier: UUID
    actor: UUID
    providers: list[FakeProvider] = field(default_factory=list)
    extractor: FakeExtractor | None = None

    async def request(
        self,
        method: str,
        path: str,
        body: dict | None = None,
        key: UUID | None = None,
        store: UUID | None = None,
    ):
        return await self.client.request(
            method,
            path,
            json=body,
            params={"store_id": str(store or self.store)},
            headers={"Idempotency-Key": str(key or uuid4())},
        )

    def draft_body(self, **values) -> dict:
        return {
            "store_id": str(self.store),
            "client_draft_id": str(uuid4()),
            "scheme": "GTIN",
            "barcode": GTIN,
            **values,
        }

    async def comparison(self, draft_id: str) -> dict:
        response = await self.request("GET", f"{PREFIX}/drafts/{draft_id}/comparison")
        assert response.status_code == 200, response.text
        return response.json()


@pytest.fixture
async def fixture_data(
    concurrent_sessions: Sessions, monkeypatch: pytest.MonkeyPatch
) -> AsyncIterator[Data]:
    async with concurrent_sessions() as db:
        entity = LegalEntity(code="ING", legal_name="Ingestion test")
        supplier = Supplier(code="F1", name="Fixture supplier")
        receiver, manager, picker = [User(account_type="STAFF") for _ in range(3)]
        db.add_all([entity, supplier, receiver, manager, picker])
        await db.flush()
        store = Store(legal_entity_id=entity.id, code="A", name="Intake")
        other = Store(legal_entity_id=entity.id, code="B", name="Other store")
        db.add_all([store, other])
        await db.flush()
        for actor, role in (
            (receiver, RoleCode.RECEIVER),
            (manager, RoleCode.MANAGER),
            (picker, RoleCode.PICKER_PACKER),
        ):
            await grant_role(db, user_id=actor.id, role=role, store_id=store.id, request_id=uuid4())
        evidence, other_evidence = [
            EvidenceObject(
                store_id=shop.id,
                uploaded_by=receiver.id,
                category="LABEL",
                object_key=f"private/{uuid4()}",
                checksum_sha256="a" * 64,
                size_bytes=7,
                content_type="image/png",
            )
            for shop in (store, other)
        ]
        db.add_all([evidence, other_evidence])
        await db.flush()
        ids = (
            store.id,
            other.id,
            receiver.id,
            manager.id,
            picker.id,
            evidence.id,
            other_evidence.id,
            supplier.id,
        )

    async def override_db():
        async with concurrent_sessions() as db:
            yield db

    async def override_actor():
        return ActorContext(data.actor, mfa_verified=True)

    async def no_throttle(*_):
        return None

    async def evidence_bytes(_):
        return b"fixture"

    monkeypatch.setattr(ingestion_router, "_throttle", no_throttle)
    monkeypatch.setattr(ingestion_router, "download", evidence_bytes)
    app.dependency_overrides[get_db_session] = override_db
    app.dependency_overrides[get_staff_actor] = override_actor
    app.dependency_overrides[get_barcode_providers] = lambda: data.providers
    app.dependency_overrides[get_label_extractor] = lambda: data.extractor
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            data = Data(client, *ids, ids[2])
            yield data
    finally:
        for dependency in (
            get_db_session,
            get_staff_actor,
            get_barcode_providers,
            get_label_extractor,
        ):
            app.dependency_overrides.pop(dependency)


def expect_error(response, status: int, code: str):
    assert response.status_code == status, response.text
    assert response.json()["detail"]["code"] == code


def provider(
    name: str, mode: str, value: str | None = None, *, licensed: bool = False
) -> FakeProvider:
    return FakeProvider(
        ProviderSettings(
            name=name,
            group="LICENSED" if licensed else "OPEN",
            endpoint="https://example.invalid/barcode",
            enabled=True,
            authorized=True,
            trusted=True,
            timeout_seconds=0.02,
        ),
        mode,
        ProviderReply(fields=[SuggestedField(field="name", value=value, confidence=77)])
        if value
        else None,
    )


async def test_provider_lookup_cache_fallback_and_conflicts(
    fixture_data: Data, concurrent_sessions: Sessions
):
    data = fixture_data
    body = {"store_id": str(data.store), "scheme": "GTIN", "barcode": GTIN}
    path = f"{PREFIX}/barcode-lookups"
    unknown = await data.request("POST", path, body)
    assert unknown.json()["tier"] == 4 and unknown.json()["normalized_barcode"] == CANONICAL
    expect_error(
        await data.request("POST", path, body | {"barcode": "036000291453"}), 422, "INVALID_BARCODE"
    )
    data.providers = [
        provider("a", "match", "Biscuit"),
        provider("b", "match", "Cookies"),
        provider("c", "timeout"),
        provider("d", "error"),
        provider("e", "match", "Hidden", licensed=True),
    ]
    key = uuid4()
    looked_up = await data.request("POST", path, body, key)
    assert looked_up.status_code == 200, looked_up.text
    assert looked_up.json()["tier"] == 3 and "CONFLICTING_VALUES" in looked_up.json()["reasons"]
    assert [(item["provider"], item["status"]) for item in looked_up.json()["results"]] == [
        ("a", "MATCH"),
        ("b", "MATCH"),
        ("c", "TIMEOUT"),
        ("d", "ERROR"),
        ("e", "DISABLED"),
    ]
    replay = await data.request("POST", path, body | {"barcode": CANONICAL}, key)
    assert replay.json() == looked_up.json()
    new_scan = await data.request("POST", path, body)
    assert new_scan.json()["lookup_id"] != looked_up.json()["lookup_id"]
    assert [entry.calls for entry in data.providers] == [1, 1, 2, 1, 0]
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(BarcodeLookup)) == 3


async def test_offline_replay_scope_and_concurrent_revision(fixture_data: Data):
    data = fixture_data
    draft = data.draft_body()
    request = {"action": "CREATE", "draft": draft}
    key = uuid4()
    path = f"{PREFIX}/sync"
    first = await data.request("POST", path, request, key)
    assert first.status_code == 200, first.text
    assert (await data.request("POST", path, request, key)).json() == first.json()
    assert (await data.request("POST", path, request)).json() == first.json()
    draft_id = first.json()["id"]
    data.actor = data.picker
    expect_error(
        await data.request("GET", f"{PREFIX}/drafts/{draft_id}"), 403, "STORE_SCOPE_DENIED"
    )
    data.actor = data.receiver
    expect_error(
        await data.request("GET", f"{PREFIX}/drafts/{draft_id}", store=data.other),
        403,
        "STORE_SCOPE_DENIED",
    )
    keys = [uuid4(), uuid4()]
    bodies = [
        {
            "action": "CAPTURE",
            "draft_id": draft_id,
            "store_id": str(data.store),
            "update": {"expected_revision": 1, "fields": [{"field": "name", "value": value}]},
        }
        for value in ("One", "Two")
    ]
    outcomes = await gather(
        *(data.request("POST", path, body, key) for body, key in zip(bodies, keys, strict=True))
    )
    assert sorted(item.status_code for item in outcomes) == [200, 409]
    position = next(i for i, item in enumerate(outcomes) if item.status_code == 200)
    assert (await data.request("POST", path, bodies[position], keys[position])).json() == outcomes[
        position
    ].json()
    expect_error(
        await data.request("POST", path, bodies[1 - position], keys[position]),
        409,
        "IDEMPOTENCY_CONFLICT",
    )
    details = await data.comparison(draft_id)
    assert details["draft"]["revision"] == 2 and len(details["observations"]) == 1


async def _attach(data: Data, base: str, revision: int, evidence: UUID | None = None) -> int:
    response = await data.request(
        "POST",
        base + "/evidence",
        {"expected_revision": revision, "evidence_id": str(evidence or data.evidence)},
    )
    assert response.status_code == 200, response.text
    return response.json()["revision"]


async def _confirm(
    data: Data, base: str, revision: int, observation: dict, *, resolve: bool = False
) -> int:
    path = "conflicts/resolve" if resolve else "confirmations"
    response = await data.request(
        "POST",
        f"{base}/{path}",
        {
            "expected_revision": revision,
            "observation_id": observation["id"],
            "evidence_id": str(data.evidence),
            "reason": "Confirmed against physical package",
        },
    )
    assert response.status_code == 200, response.text
    return response.json()["revision"]


async def _review(data: Data, base: str, revision: int) -> int:
    response = await data.request(
        "POST",
        base + "/workflow/request-review",
        {"expected_revision": revision, "reason": "Ready for review"},
    )
    assert response.status_code == 200, response.text
    return response.json()["revision"]


@pytest.mark.parametrize("pack", [False, True])
async def test_extraction_confirmation_submission_and_authorized_review(
    pack: bool,
    fixture_data: Data,
    concurrent_sessions: Sessions,
):
    data = fixture_data
    data.extractor = FakeExtractor()
    data.providers = [provider("external", "match", "Vendor name")]
    lookup = await data.request(
        "POST",
        f"{PREFIX}/barcode-lookups",
        {
            "store_id": str(data.store),
            "scheme": "GTIN",
            "barcode": GTIN,
        },
    )
    created = await data.request(
        "POST", f"{PREFIX}/drafts", data.draft_body(lookup_id=lookup.json()["lookup_id"])
    )
    assert created.status_code == 200, created.text
    draft_id = created.json()["id"]
    base = f"{PREFIX}/drafts/{draft_id}"
    expect_error(
        await data.request(
            "POST",
            base + "/evidence",
            {
                "expected_revision": 1,
                "evidence_id": str(data.other_evidence),
            },
        ),
        404,
        "EVIDENCE_NOT_FOUND",
    )
    revision = await _attach(data, base, 1)
    extracted = await data.request(
        "POST",
        base + "/extractions",
        {
            "expected_revision": revision,
            "evidence_id": str(data.evidence),
        },
    )
    assert extracted.status_code == 200, extracted.text
    assert extracted.json()["status"] == "SUCCEEDED"
    result = await data.request("GET", base + "/extractions/" + extracted.json()["id"])
    assert result.json()["provider"] == "fixture-extractor"

    capture = await data.request(
        "PATCH",
        base,
        {
            "expected_revision": extracted.json()["draft_revision"],
            "fields": [
                {"field": "name", "value": "Actual name"},
                {"field": "is_packaged_food", "value": True},
            ],
        },
    )
    assert capture.status_code == 200, capture.text
    details = await data.comparison(draft_id)
    assert details["conflicts"] == ["name"]
    ocr = {item["field"]: item for item in details["observations"] if item["source"] == "OCR"}
    assert ocr["expiry_printed"]["value"] == "02/03/27"
    assert ocr["expiry_printed"]["confidence"] == 31 and not ocr["expiry_printed"]["confirmed"]
    assert ocr["brand"]["evidence_id"] == str(data.evidence)
    assert ocr["brand"]["extraction_id"] == extracted.json()["id"]
    assert details["results"][0]["status"] == "MATCH"

    revision = await _review(data, base, capture.json()["revision"])
    expect_error(
        await data.request("POST", base + "/submit", {"expected_revision": revision}),
        409,
        "DRAFT_FIELD_CONFLICT",
    )
    data.actor = data.manager
    queue = await data.request("GET", "/v1/manager/ingestion/drafts")
    assert queue.json()["items"][0]["id"] == draft_id
    correction = await data.request(
        "POST",
        base + "/workflow/request-correction",
        {
            "expected_revision": revision,
            "reason": "Resolve product name",
        },
    )
    assert correction.status_code == 200
    data.actor = data.receiver
    fields = {item["field"]: item for item in details["observations"] if item["source"] == "STAFF"}
    revision = await _confirm(
        data, base, correction.json()["revision"], fields["name"], resolve=True
    )
    revision = await _review(data, base, revision)
    expect_error(
        await data.request("POST", base + "/submit", {"expected_revision": revision}),
        422,
        "HUMAN_CONFIRMATION_REQUIRED",
    )
    data.actor = data.manager
    correction = await data.request(
        "POST",
        base + "/workflow/request-correction",
        {
            "expected_revision": revision,
            "reason": "Confirm food classification",
        },
    )
    data.actor = data.receiver
    revision = await _confirm(data, base, correction.json()["revision"], fields["is_packaged_food"])
    revision = await _review(data, base, revision)
    key = uuid4()
    body = {"expected_revision": revision}
    if pack:
        body["product_type"] = "MANUFACTURER_COMBO"
    submitted = await data.request("POST", base + "/submit", body, key)
    assert submitted.status_code == 200, submitted.text
    assert submitted.json()["created_version"] and submitted.json()["draft"]["state"] == "SUBMITTED"
    assert (await data.request("POST", base + "/submit", body, key)).json() == submitted.json()
    changed = dict(body, product_type="STANDARD" if pack else "MANUFACTURER_COMBO")
    expect_error(
        await data.request("POST", base + "/submit", changed, key), 409, "IDEMPOTENCY_CONFLICT"
    )
    data.actor = data.manager
    review = await data.request("GET", "/v1/manager/review-queue")
    assert any(
        item["product_version_id"] == submitted.json()["draft"]["submitted_version_id"]
        and "VERSION_UNAPPROVED" in item["ineligibility"]
        for item in review.json()["items"]
    )
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(ProductVersion)) == 1
        version = await db.scalar(select(ProductVersion))
        sku = await db.get(Sku, version.sku_id)
        assert sku.product_type == ("MANUFACTURER_COMBO" if pack else "STANDARD")
        label = await db.get(ProductLabelVersion, version.label_version_id)
        assert label.declarations["allergens"] == {"state": "UNCAPTURED", "value": None}
        assert version.brand is None
        for table in (
            Lot,
            StoreInventory,
            StockMovement,
            ProductDataDecision,
            ProductAuthenticityDecision,
        ):
            assert await db.scalar(select(func.count()).select_from(table)) == 0
        event = await db.scalar(
            select(AuditEvent).where(AuditEvent.action == "ingestion.draft.submit")
        )
        assert event.actor_user_id == data.receiver and event.request_id == key
        with pytest.raises(DBAPIError, match="append-only"):
            async with db.begin_nested():
                await db.execute(
                    text("DELETE FROM evidence_objects WHERE id = :id"), {"id": data.evidence}
                )


def test_evidence_requires_decodable_content_and_size_limit():
    buffer = BytesIO()
    Image.new("RGB", (2, 2)).save(buffer, format="PNG")
    png = buffer.getvalue()
    assert len(evidence_digest(EvidenceCategory.FRONT, "image/png", png)) == 64
    with pytest.raises(CommandProblem, match="INVALID_EVIDENCE_FILE"):
        evidence_digest(EvidenceCategory.FRONT, "image/png", png[:12])
    with pytest.raises(CommandProblem, match="INVALID_EVIDENCE_FILE"):
        evidence_digest(EvidenceCategory.FRONT, "image/jpeg", png)
    with pytest.raises(CommandProblem, match="EVIDENCE_TOO_LARGE"):
        evidence_digest(EvidenceCategory.FRONT, "image/png", b"x" * (8 * 1024 * 1024 + 1))
    pdf = PdfWriter()
    pdf.add_blank_page(width=10, height=10)
    buffer = BytesIO()
    pdf.write(buffer)
    assert (
        len(evidence_digest(EvidenceCategory.PURCHASE, "application/pdf", buffer.getvalue())) == 64
    )
    with pytest.raises(CommandProblem, match="INVALID_EVIDENCE_FILE"):
        evidence_digest(EvidenceCategory.PURCHASE, "application/pdf", b"%PDF-1.7\nmisleading")


def test_tier_two_requires_trusted_complete_physical_agreement():
    values = {
        "name": "Fixture tea",
        "brand": "Fixture",
        "net_quantity": "250",
        "quantity_unit": "g",
        "mrp_paise": 5000,
    }
    matched = result(
        "fixture-adapter",
        "PROVIDER",
        "MATCH",
        trusted=True,
        fields=[SuggestedField(field=field, value=value) for field, value in values.items()],
    )
    assert trust([matched], values, False) == (2, ["TRUSTED_SOURCE_CORROBORATED_BY_LABEL"])
    assert trust([matched], values | {"mrp_paise": 4800}, False)[0] == 3
    assert trust([matched], values, True)[0] == 3
    assert trust([matched.model_copy(update={"trusted": False})], values, False)[0] == 3


async def _approved_version(
    data: Data, sessions: Sessions, product_type: str = "STANDARD"
) -> tuple[UUID, UUID]:
    async with sessions() as db:
        category = Category(code="INTAKE", name="Fixture category")
        product = Product(created_by=data.picker)
        db.add_all([category, product])
        await db.flush()
        sku = Sku(product_id=product.id, sku_code="KNOWN", product_type=product_type)
        db.add(sku)
        await db.flush()
        label = ProductLabelVersion(
            sku_id=sku.id,
            version=1,
            is_packaged_food=False,
            created_by=data.picker,
            declarations={"manufacturer": {"state": "CAPTURED", "value": "Original plant"}},
        )
        db.add_all([label, SkuBarcode(sku_id=sku.id, scheme="GTIN", normalized_code=CANONICAL)])
        await db.flush()
        version = ProductVersion(
            sku_id=sku.id,
            label_version_id=label.id,
            version=1,
            name="Known item",
            brand="Fixture",
            category_id=category.id,
            net_quantity=Decimal("250.0000"),
            quantity_unit="g",
            mrp_paise=5000,
            created_by=data.picker,
        )
        db.add(version)
        await db.flush()
        bundle = await make_bundle(db, data.store, [data.evidence], {EvidenceCategory.LABEL})
        db.add(
            ProductDataDecision(
                store_id=data.store,
                product_version_id=version.id,
                actor_user_id=data.manager,
                outcome="APPROVED",
                reason="Pre-existing approved fixture",
                evidence_bundle_id=bundle,
                request_id=uuid4(),
            )
        )
        return sku.id, version.id


@pytest.mark.parametrize("product_type", ["STANDARD", "MANUFACTURER_COMBO"])
@pytest.mark.parametrize("changed_label", [False, True])
async def test_approved_match_reuse_or_material_revision(
    fixture_data: Data,
    concurrent_sessions: Sessions,
    changed_label: bool,
    product_type: str,
):
    data = fixture_data
    sku_id, original = await _approved_version(data, concurrent_sessions, product_type)
    external = provider("external", "match", "Other")
    data.providers = [external]
    lookup = await data.request(
        "POST",
        f"{PREFIX}/barcode-lookups",
        {
            "store_id": str(data.store),
            "scheme": "GTIN",
            "barcode": GTIN,
        },
    )
    assert lookup.status_code == 200, lookup.text
    assert lookup.json()["tier"] == 1 and external.calls == 0
    assert lookup.json()["results"][0]["version_id"] == str(original)
    draft = await data.request(
        "POST", f"{PREFIX}/drafts", data.draft_body(lookup_id=lookup.json()["lookup_id"])
    )
    assert draft.status_code == 200, draft.text
    draft_id = draft.json()["id"]
    base = f"{PREFIX}/drafts/{draft_id}"
    revision = await _attach(data, base, 1)
    if changed_label:
        data.actor = data.manager
        edit = await data.request(
            "PATCH",
            base,
            {
                "expected_revision": revision,
                "fields": [
                    {
                        "field": "manufacturer",
                        "value": {"state": "CAPTURED", "value": "Another plant"},
                    },
                ],
            },
        )
        assert edit.status_code == 200, edit.text
        revision = edit.json()["revision"]
        data.actor = data.receiver
    comparison = await data.comparison(draft_id)
    for name in ("name", "is_packaged_food"):
        observation = next(item for item in comparison["observations"] if item["field"] == name)
        revision = await _confirm(data, base, revision, observation)
    if changed_label:
        observation = next(
            item
            for item in comparison["observations"]
            if item["field"] == "manufacturer" and item["source"] == "STAFF"
        )
        revision = await _confirm(data, base, revision, observation, resolve=True)
    revision = await _review(data, base, revision)
    override = {"expected_revision": revision, "product_type": "MANUFACTURER_COMBO"}
    expect_error(
        await data.request("POST", base + "/submit", override), 409, "EXISTING_PRODUCT_TYPE_LOCKED"
    )
    submitted = await data.request("POST", base + "/submit", {"expected_revision": revision})
    assert submitted.status_code == 200, submitted.text
    assert submitted.json()["created_version"] is changed_label
    new = UUID(submitted.json()["draft"]["submitted_version_id"])
    assert (new != original) is changed_label
    async with concurrent_sessions() as db:
        version = await db.get(ProductVersion, new)
        label = await db.get(ProductLabelVersion, version.label_version_id)
        assert version.sku_id == sku_id
        assert (await db.get(Sku, sku_id)).product_type == product_type
        assert label.declarations["manufacturer"]["value"] == (
            "Another plant" if changed_label else "Original plant"
        )
        assert await db.scalar(select(func.count()).select_from(ProductDataDecision)) == 1
        if changed_label:
            assert label.version == 2
            assert set(
                await db.scalars(
                    select(ProductVersionContributor.user_id).where(
                        ProductVersionContributor.product_version_id == new,
                    )
                )
            ) == {data.picker, data.manager, data.receiver}


async def test_supplier_feed_and_purchase_reference_scoping(
    fixture_data: Data, concurrent_sessions: Sessions
):
    data = fixture_data
    async with concurrent_sessions() as db:
        db.add(
            SupplierCatalogueEntry(
                store_id=data.store,
                supplier_id=data.supplier,
                scheme="GTIN",
                normalized_barcode=CANONICAL,
                purchase_ref="PO-47",
                fields={"name": "Supplier candidate"},
                authorized=True,
            )
        )
    result = await data.request(
        "POST",
        f"{PREFIX}/barcode-lookups",
        {
            "store_id": str(data.store),
            "supplier_id": str(data.supplier),
            "scheme": "GTIN",
            "barcode": GTIN,
        },
    )
    assert result.status_code == 200 and result.json()["tier"] == 3
    assert result.json()["results"][0]["source"] == "SUPPLIER"
    sku, _ = await _approved_version(data, concurrent_sessions)
    async with concurrent_sessions() as db:
        assert (
            await receipt_reference_status(db, data.store, data.supplier, "PO-47", {sku})
            == ReceiptReferenceStatus.MATCHED
        )
        assert (
            await receipt_reference_status(db, data.store, data.supplier, "PO-47", {uuid4()})
            == ReceiptReferenceStatus.MISMATCH
        )
        assert (
            await receipt_reference_status(db, data.store, uuid4(), "PO-47", {sku})
            == ReceiptReferenceStatus.MISMATCH
        )
        assert (
            await receipt_reference_status(db, data.store, data.supplier, "UNKNOWN", {sku})
            == ReceiptReferenceStatus.UNVERIFIED
        )


async def test_submission_rolls_back_partial_catalogue_creation(
    fixture_data: Data, concurrent_sessions: Sessions
):
    data = fixture_data
    async with concurrent_sessions() as db:
        product = Product(created_by=data.receiver)
        db.add(product)
        await db.flush()
        db.add(Sku(product_id=product.id, sku_code="MANUAL-42", is_active=False))
    draft = await data.request(
        "POST", f"{PREFIX}/drafts", data.draft_body(scheme="INTERNAL", barcode="MANUAL-42")
    )
    assert draft.status_code == 200, draft.text
    draft_id = draft.json()["id"]
    base = f"{PREFIX}/drafts/{draft_id}"
    revision = await _attach(data, base, 1)
    captured = await data.request(
        "PATCH",
        base,
        {
            "expected_revision": revision,
            "fields": [
                {"field": "name", "value": "Replacement"},
                {"field": "is_packaged_food", "value": False},
            ],
        },
    )
    revision = captured.json()["revision"]
    for observation in (await data.comparison(draft_id))["observations"]:
        revision = await _confirm(data, base, revision, observation)
    revision = await _review(data, base, revision)
    expect_error(
        await data.request("POST", base + "/submit", {"expected_revision": revision}),
        409,
        "CATALOGUE_IDENTITY_CONFLICT",
    )
    async with concurrent_sessions() as db:
        assert await db.scalar(select(func.count()).select_from(Product)) == 1
        assert await db.scalar(select(func.count()).select_from(ProductVersion)) == 0
        assert (await db.get(Draft, UUID(draft_id))).state == "REVIEW"


@pytest.mark.parametrize("schema", [RecipeCreate, RecipeEdit])
def test_manufacturer_pack_is_not_a_recipe_type(schema):
    with pytest.raises(ValidationError) as error:
        schema.model_validate({"product_type": "MANUFACTURER_COMBO", "reason": "Sealed pack"})
    assert any(
        item["loc"] == ("product_type",) and item["type"] == "literal_error"
        for item in error.value.errors()
    )

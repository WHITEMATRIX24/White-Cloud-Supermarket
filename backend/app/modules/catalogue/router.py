from asyncio import to_thread
from datetime import UTC, datetime
from typing import Annotated, Literal, Self
from uuid import UUID, uuid5

from fastapi import (
    APIRouter,
    Depends,
    File,
    Form,
    Header,
    HTTPException,
    Query,
    Request,
    UploadFile,
)
from fastapi.exceptions import RequestValidationError
from fastapi.responses import Response
from fastapi.routing import APIRoute
from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import and_, case, func, literal, or_, select, text, union
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.db.session import get_db_session
from app.modules.audit.service import record_event
from app.modules.authenticity.service import lot_decision, product_decision
from app.modules.catalogue.combo_recipes import (
    RecipeCreate,
    RecipeEdit,
    RecipeResult,
    create_recipe,
    recipe_editable,
    update_recipe,
)
from app.modules.catalogue.commands import authorize, claim
from app.modules.catalogue.decisions import approval, decide_data, decide_lot, decide_product
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import (
    COMBO_CATEGORY_ID,
    Category,
    ProductVersion,
    Sku,
    SkuBarcode,
    SkuComboComponent,
)
from app.modules.catalogue.publication import (
    CatalogueItem,
    change_listing,
    component_offers,
    current_price,
    publication_status,
    schedule_price,
    store_listing,
    store_offer,
)
from app.modules.catalogue.publication_models import (
    CategoryPublicationPolicy,
    ProductVersionOrigin,
    PublicationCommand,
    StoreListing,
)
from app.modules.catalogue.receiving import (
    ReceivingChoice,
    receiving_classifications,
    receiving_suppliers,
)
from app.modules.catalogue.versions import (
    DeclarationKey,
    LabelContent,
    Text,
    VersionContent,
    assess_version,
    create_revision,
    custom_offer,
    lock_sku,
    missing_label_fields,
    required_label_fields,
    scoped_version,
    version_contributors,
)
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.identity.router import get_staff_actor
from app.modules.ingestion.evidence import (
    MAX_EVIDENCE_BYTES,
    EvidenceCategory,
    bundle_evidence_ids,
    download,
    evidence_digest,
    evidence_for_store,
    upload,
)
from app.modules.ingestion.review import (
    correction_in_progress,
    submitted_versions,
    superseded_correction_versions,
    withdrawn_only_versions,
)
from app.modules.inventory.assembly import AssemblyReview, assembly_review
from app.modules.inventory.eligibility import (
    defer_authenticity_hold,
    lot_details,
    received_versions,
    version_lot_ids,
)
from app.modules.platform.models import Store
from app.modules.platform.stores import is_active_store


class WorkflowRoute(APIRoute):
    def get_route_handler(self):
        handler = super().get_route_handler()

        async def handle(request: Request) -> Response:
            try:
                return await handler(request)
            except RequestValidationError as error:
                fields = [".".join(map(str, issue["loc"])) for issue in error.errors()]
                raise HTTPException(
                    422, detail={"code": "VALIDATION_ERROR", "reasons": fields}
                ) from error
            except HTTPException as error:
                if error.status_code == 401:
                    raise HTTPException(
                        401,
                        detail={"code": "AUTHENTICATION_REQUIRED", "reasons": []},
                        headers=error.headers,
                    ) from error
                raise
            except CommandProblem as error:
                raise HTTPException(
                    error.status,
                    detail={
                        "code": error.code,
                        "reasons": error.reasons,
                    },
                ) from error

        return handle


class WorkflowErrorDetail(BaseModel):
    code: str
    reasons: list[str]


class WorkflowError(BaseModel):
    detail: WorkflowErrorDetail


READ_ERRORS = {
    401: {"model": WorkflowError, "description": "Staff authentication required"},
    403: {"model": WorkflowError, "description": "Role or store scope denied"},
    404: {"model": WorkflowError, "description": "Resource unavailable in this scope"},
}
WRITE_ERRORS = READ_ERRORS | {
    409: {
        "model": WorkflowError,
        "description": "Stale revision, conflicting request, or ineligible state",
    },
}
STORAGE_ERROR = {
    503: {"model": WorkflowError, "description": "Private evidence storage unavailable"}
}
router = APIRouter(
    route_class=WorkflowRoute,
    responses={
        422: {"model": WorkflowError, "description": "Invalid request or evidence"},
    },
)
Db = Annotated[AsyncSession, Depends(get_db_session)]
Actor = Annotated[ActorContext, Depends(get_staff_actor)]
RequestId = Annotated[UUID, Header(alias="Idempotency-Key")]
DataAction = Literal["approve", "reject", "request-correction"]
ProductAction = Literal["verify", "hold", "reject"]
LotAction = Literal["verify", "hold", "reject", "release"]


class CommandBody(BaseModel):
    model_config = ConfigDict(extra="forbid")
    store_id: UUID
    reason: Text


class DataDecisionBody(CommandBody):
    expected_decision_id: UUID | None
    evidence_ids: list[UUID] = Field(min_length=1, max_length=20)


class VerificationBody(DataDecisionBody):
    risk_reasons: list[Text] = Field(default_factory=list, max_length=20)


class PackingCheck(BaseModel):
    assembly_id: UUID
    components_checked: Literal[True]
    dates_checked: Literal[True]
    packing_checked: Literal[True]


class LotVerificationBody(VerificationBody):
    packing_check: PackingCheck | None = None
    hold_cause: Literal["AUTHENTICITY_HOLD", "DAMAGE", "EXPIRY", "OTHER"] | None = None


class RevisionBody(CommandBody):
    content: VersionContent


class ListingBody(CommandBody):
    expected_revision: int = Field(ge=0, strict=True)


class PriceBody(ListingBody):
    price_paise: int = Field(ge=0, le=2_147_483_647, strict=True)
    currency: Literal["INR"] = "INR"
    starts_at: AwareDatetime
    ends_at: AwareDatetime
    replace_price_id: UUID | None = None

    @model_validator(mode="after")
    def validate_interval(self) -> Self:
        if self.starts_at >= self.ends_at:
            raise ValueError("Price interval must have a positive duration")
        return self


class DecisionResult(BaseModel):
    decision_id: UUID
    outcome: str
    moved_quantity: int = 0


class RevisionResult(BaseModel):
    product_version_id: UUID
    version: int


class ListingResult(BaseModel):
    listing_id: UUID
    enabled: bool
    revision: int


class PriceResult(BaseModel):
    price_id: UUID
    listing_revision: int


class PolicyBody(BaseModel):
    model_config = ConfigDict(extra="forbid")
    reason: Text
    expected_revision: int = Field(ge=0, strict=True)
    min_shelf_life_days: int = Field(ge=0, le=3650, strict=True)
    expiry_required: bool
    declarations: dict[
        DeclarationKey,
        Annotated[
            list[Literal["CAPTURED", "NOT_DECLARED", "NOT_APPLICABLE"]],
            Field(min_length=1, max_length=3),
        ],
    ]


class PolicyResult(BaseModel):
    category_id: UUID
    revision: int


class EvidenceResult(BaseModel):
    evidence_id: UUID
    content_type: str
    size_bytes: int
    checksum_sha256: str
    category: EvidenceCategory


class ReviewDecision(BaseModel):
    decision_id: UUID
    outcome: str
    actor_user_id: UUID
    reason: str
    risk_reasons: list[str]
    evidence_ids: list[UUID]
    decided_at: datetime


class ReviewItem(BaseModel):
    product_type: str = "STANDARD"
    review_status: str = "PENDING"
    correction_in_progress: bool = False
    version: int
    superseded: bool = False
    product_version_id: UUID
    sku_id: UUID
    name: str
    approval: ReviewDecision | None
    authenticity: ReviewDecision | None
    listing_revision: int
    ineligibility: list[str]


class ReviewPage(BaseModel):
    items: list[ReviewItem]
    next_after: UUID | None


class CurrentPriceView(BaseModel):
    id: UUID
    price_paise: int
    starts_at: datetime
    ends_at: datetime


class ComboComponentView(BaseModel):
    sku_id: UUID
    sku_code: str
    quantity: int
    free_quantity: int


class ProductReview(ReviewItem):
    manager_offer: bool = False
    offer_available: int = 0
    offer_price_paise: int | None = None
    offer_products: list[str] = Field(default_factory=list)
    combo_components: list[ComboComponentView] = Field(default_factory=list)
    combo_revision: int = 0
    combo_tax_mode: str = "ZERO_ONLY"
    combo_tax_review_ref: str | None = None
    combo_recipe_editable: bool = False
    missing_label_fields: list[str] = []
    required_label_fields: dict[str, list[str]] = {}
    current_price: CurrentPriceView | None = None
    label: LabelContent | None
    contributor_ids: list[UUID]
    lot_ids: list[UUID]
    more_lots: bool
    sku_code: str
    label_version_id: UUID
    version: int
    mrp_paise: int | None
    brand: str | None
    variant: str | None
    category_id: UUID | None
    tax_classification_id: UUID | None
    versions: list["VersionReference"]
    barcodes: list["ReviewBarcode"]


class VersionReference(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    version: int
    name: str
    label_version_id: UUID
    created_at: datetime


class ReviewBarcode(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    scheme: str
    normalized_code: str
    retired_at: datetime | None


class LotReview(BaseModel):
    assembly: AssemblyReview | None = None
    lot_id: UUID
    product_version_id: UUID
    status: str
    blocked_cause: str
    authenticity: ReviewDecision | None


class CataloguePage(BaseModel):
    items: list[CatalogueItem]
    next_after: UUID | None


async def _save[Result: BaseModel](
    db: AsyncSession, command: PublicationCommand, result: Result
) -> Result:
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result


@router.put(
    "/admin/categories/{category_id}/publication-policy",
    tags=["catalogue review"],
    responses=WRITE_ERRORS,
)
async def configure_policy(
    category_id: UUID,
    body: PolicyBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> PolicyResult:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_RULES):
        raise CommandProblem(403, "POLICY_SCOPE_DENIED")
    command = await claim(
        db, actor.user_id, key, f"policy:{category_id}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return PolicyResult.model_validate(command.result)
    category = await db.scalar(select(Category).where(Category.id == category_id).with_for_update())
    if category is None:
        raise CommandProblem(404, "CATEGORY_NOT_FOUND")
    policy = await db.get(CategoryPublicationPolicy, category_id)
    if (policy.revision if policy else 0) != body.expected_revision:
        raise CommandProblem(409, "REVISION_CONFLICT")
    if body.declarations.get("manufacturer", ["CAPTURED"]) != ["CAPTURED"]:
        raise CommandProblem(422, "MANUFACTURER_MUST_BE_CAPTURED")
    if policy is None:
        policy = CategoryPublicationPolicy(category_id=category_id, revision=0)
        db.add(policy)
    policy.revision += 1
    policy.min_shelf_life_days = body.min_shelf_life_days
    policy.expiry_required = body.expiry_required
    policy.declarations = body.declarations
    record_event(
        db,
        action="catalogue.policy.configure",
        outcome="SUCCESS",
        target_type="category",
        target_id=category_id,
        actor_user_id=actor.user_id,
        request_id=key,
        facts={"revision": str(policy.revision), "reason": body.reason},
    )
    return await _save(db, command, PolicyResult(category_id=category_id, revision=policy.revision))


@router.post(
    "/staff/catalogue/versions/{base_id}/revisions",
    tags=["catalogue review"],
    responses=WRITE_ERRORS,
)
async def revise_version(
    base_id: UUID, body: RevisionBody, key: RequestId, actor: Actor, db: Db
) -> RevisionResult:
    await authorize(db, actor, body.store_id, PermissionCode.INGESTION_EDIT)
    command = await claim(
        db, actor.user_id, key, f"version:{base_id}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return RevisionResult.model_validate(command.result)
    base = await scoped_version(db, body.store_id, base_id)
    await lock_sku(db, base.sku_id)
    await scoped_version(db, body.store_id, base_id)
    version = await create_revision(db, base, body.store_id, actor.user_id, body.content)
    record_event(
        db,
        action="catalogue.version.revise",
        outcome="SUCCESS",
        target_type="product_version",
        target_id=version.id,
        actor_user_id=actor.user_id,
        store_id=body.store_id,
        request_id=key,
        facts={"reason": body.reason, "predecessor_id": str(base_id)},
    )
    return await _save(
        db, command, RevisionResult(product_version_id=version.id, version=version.version)
    )


@router.post(
    "/manager/products/{version_id}/approval/{action}",
    tags=["catalogue review"],
    responses=WRITE_ERRORS,
)
async def product_data_decision(
    version_id: UUID,
    action: DataAction,
    body: DataDecisionBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> DecisionResult:
    await authorize(db, actor, body.store_id, PermissionCode.PRODUCT_APPROVE)
    command = await claim(
        db, actor.user_id, key, f"data:{version_id}:{action}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return DecisionResult.model_validate(command.result)
    version = await scoped_version(db, body.store_id, version_id)
    await lock_sku(db, version.sku_id)
    await scoped_version(db, body.store_id, version_id)
    outcome = {
        "approve": "APPROVED",
        "reject": "REJECTED",
        "request-correction": "CORRECTION_REQUESTED",
    }[action]
    decision = await decide_data(
        db,
        version=version,
        store_id=body.store_id,
        actor_id=actor.user_id,
        request_id=key,
        outcome=outcome,
        reason=body.reason,
        evidence_ids=body.evidence_ids,
        expected_id=body.expected_decision_id,
    )
    return await _save(db, command, DecisionResult(decision_id=decision, outcome=outcome))


@router.post(
    "/manager/products/{version_id}/authenticity/{action}",
    tags=["catalogue review"],
    responses=WRITE_ERRORS,
)
async def product_verification(
    version_id: UUID,
    action: ProductAction,
    body: VerificationBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> DecisionResult:
    await authorize(db, actor, body.store_id, PermissionCode.PRODUCT_VERIFY)
    command = await claim(
        db, actor.user_id, key, f"product:{version_id}:{action}", body.model_dump(mode="json")
    )
    if command.result is not None:
        if command.result.get("stock_hold_deferred"):
            raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
        return DecisionResult.model_validate(command.result)
    version = await scoped_version(db, body.store_id, version_id)
    await lock_sku(db, version.sku_id)
    await scoped_version(db, body.store_id, version_id)
    outcome = {"verify": "VERIFIED", "hold": "HELD", "reject": "REJECTED"}[action]
    try:
        async with db.begin_nested():
            decision = await decide_product(
                db,
                version=version,
                store_id=body.store_id,
                actor_id=actor.user_id,
                request_id=key,
                outcome=outcome,
                reason=body.reason,
                evidence_ids=body.evidence_ids,
                risk_reasons=body.risk_reasons,
                expected_id=body.expected_decision_id,
            )
    except CommandProblem as error:
        if action == "verify" or error.code != "STOCK_RECONCILIATION_REQUIRED":
            raise
        await defer_authenticity_hold(
            db,
            body.store_id,
            await version_lot_ids(db, body.store_id, version_id),
            key,
            actor.user_id,
            "AUTHENTICITY_HOLD",
        )
        command.result = {"stock_hold_deferred": True}
        await db.commit()
        raise
    return await _save(db, command, DecisionResult(decision_id=decision, outcome=outcome))


@router.post("/manager/lots/{lot_id}/{action}", tags=["catalogue review"], responses=WRITE_ERRORS)
async def lot_verification(
    lot_id: UUID,
    action: LotAction,
    body: LotVerificationBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> DecisionResult:
    permission = (
        PermissionCode.LOT_VERIFY if action == "verify" else PermissionCode.QUARANTINE_DECIDE
    )
    await authorize(db, actor, body.store_id, permission)
    if body.hold_cause is not None and action != "hold":
        raise CommandProblem(422, "HOLD_CAUSE_NOT_APPLICABLE")
    payload = body.model_dump(
        mode="json",
        exclude={k for k in ("hold_cause", "packing_check") if getattr(body, k) is None},
    )
    command = await claim(db, actor.user_id, key, f"lot:{lot_id}:{action}", payload)
    if command.result is not None:
        if command.result.get("stock_hold_deferred"):
            raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
        return DecisionResult.model_validate(command.result)
    lot, _, _ = await lot_details(db, body.store_id, lot_id)
    if lot.assembly_id is not None and action in {"verify", "release"}:
        if not body.packing_check or body.packing_check.assembly_id != lot.assembly_id:
            raise CommandProblem(422, "ASSEMBLY_CHECK_REQUIRED")
    elif body.packing_check is not None:
        raise CommandProblem(422, "ASSEMBLY_CHECK_NOT_APPLICABLE")
    version = await scoped_version(db, body.store_id, lot.product_version_id)
    await lock_sku(db, version.sku_id)
    outcome = {"verify": "VERIFIED", "hold": "HELD", "reject": "REJECTED", "release": "RELEASED"}[
        action
    ]
    try:
        async with db.begin_nested():
            decision, moved = await decide_lot(
                db,
                lot_id=lot_id,
                version=version,
                store_id=body.store_id,
                actor_id=actor.user_id,
                request_id=key,
                outcome=outcome,
                reason=(
                    f"Assembly {lot.assembly_id}: components, expiry and packing checked."
                    if body.packing_check
                    else body.reason
                ),
                evidence_ids=body.evidence_ids,
                risk_reasons=body.risk_reasons,
                expected_id=body.expected_decision_id,
                hold_cause=body.hold_cause or "OTHER",
            )
    except CommandProblem as error:
        if action not in {"hold", "reject"} or error.code != "STOCK_RECONCILIATION_REQUIRED":
            raise
        await defer_authenticity_hold(
            db, body.store_id, [lot_id], key, actor.user_id, body.hold_cause or "OTHER"
        )
        command.result = {"stock_hold_deferred": True}
        await db.commit()
        raise
    return await _save(
        db, command, DecisionResult(decision_id=decision, outcome=outcome, moved_quantity=moved)
    )


@router.post(
    "/manager/listings/{version_id}/{action}", tags=["catalogue review"], responses=WRITE_ERRORS
)
async def set_listing(
    version_id: UUID,
    action: Literal["enable", "disable"],
    body: ListingBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> ListingResult:
    await authorize(db, actor, body.store_id, PermissionCode.STORE_PUBLISH)
    command = await claim(
        db, actor.user_id, key, f"listing:{version_id}:{action}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return ListingResult.model_validate(command.result)
    version = await scoped_version(db, body.store_id, version_id)
    await lock_sku(db, version.sku_id)
    await scoped_version(db, body.store_id, version_id)
    listing = await change_listing(
        db,
        body.store_id,
        version,
        enabled=action == "enable",
        expected_revision=body.expected_revision,
        actor_id=actor.user_id,
        request_id=key,
        reason=body.reason,
    )
    return await _save(
        db,
        command,
        ListingResult(
            listing_id=listing.id,
            enabled=listing.enabled,
            revision=listing.revision,
        ),
    )


@router.post("/manager/prices/{version_id}", tags=["catalogue review"], responses=WRITE_ERRORS)
async def set_price(
    version_id: UUID,
    body: PriceBody,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> PriceResult:
    await authorize(db, actor, body.store_id, PermissionCode.STORE_PRICE)
    payload = body.model_dump(mode="json")
    if body.replace_price_id is None:
        payload.pop("replace_price_id", None)
    command = await claim(db, actor.user_id, key, f"price:{version_id}", payload)
    if command.result is not None:
        return PriceResult.model_validate(command.result)
    version = await scoped_version(db, body.store_id, version_id)
    await lock_sku(db, version.sku_id)
    await scoped_version(db, body.store_id, version_id)
    price, revision = await schedule_price(
        db,
        body.store_id,
        version,
        expected_revision=body.expected_revision,
        actor_id=actor.user_id,
        request_id=key,
        reason=body.reason,
        price_paise=body.price_paise,
        starts_at=body.starts_at,
        ends_at=body.ends_at,
        replace_price_id=body.replace_price_id,
    )
    return await _save(db, command, PriceResult(price_id=price.id, listing_revision=revision))


@router.post(
    "/staff/ingestion/evidence",
    tags=["private evidence"],
    responses=WRITE_ERRORS
    | STORAGE_ERROR
    | {
        413: {"model": WorkflowError, "description": "Evidence exceeds the upload limit"},
    },
)
async def add_evidence(
    store_id: Annotated[UUID, Form()],
    category: Annotated[EvidenceCategory, Form()],
    file: Annotated[UploadFile, File()],
    key: RequestId,
    actor: Actor,
    db: Db,
) -> EvidenceResult:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    data = await file.read(MAX_EVIDENCE_BYTES + 1)
    content_type = file.content_type or ""
    checksum = await to_thread(evidence_digest, category, content_type, data)
    fields = {
        "store_id": str(store_id),
        "category": category,
        "checksum": checksum,
        "content_type": content_type,
    }
    command = await claim(db, actor.user_id, key, "evidence:upload", fields)
    if command.result is not None:
        return EvidenceResult.model_validate(command.result)
    evidence = await upload(
        db,
        uuid5(actor.user_id, str(key)),
        store_id,
        actor.user_id,
        category,
        content_type,
        checksum,
        data,
    )
    record_event(
        db,
        action="ingestion.evidence.upload",
        outcome="SUCCESS",
        target_type="evidence",
        target_id=evidence.id,
        actor_user_id=actor.user_id,
        store_id=store_id,
        request_id=key,
        facts={"category": category.value},
    )
    return await _save(
        db,
        command,
        EvidenceResult(
            evidence_id=evidence.id,
            content_type=content_type,
            size_bytes=len(data),
            checksum_sha256=checksum,
            category=category,
        ),
    )


@router.get(
    "/staff/ingestion/evidence/{evidence_id}",
    tags=["private evidence"],
    responses=READ_ERRORS
    | STORAGE_ERROR
    | {
        200: {
            "content": {
                content_type: {"schema": {"type": "string", "format": "binary"}}
                for content_type in ("image/jpeg", "image/png", "application/pdf")
            }
        },
    },
)
async def read_evidence(evidence_id: UUID, store_id: UUID, actor: Actor, db: Db) -> Response:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    evidence = await evidence_for_store(db, store_id, evidence_id)
    if evidence is None or (
        evidence.uploaded_by != actor.user_id
        and not await has_permission(
            db,
            actor,
            PermissionCode.PRODUCT_APPROVE,
            store_id=store_id,
        )
    ):
        raise CommandProblem(404, "EVIDENCE_NOT_FOUND")
    return Response(
        await download(evidence),
        media_type=evidence.content_type,
        headers={
            "Cache-Control": "private, no-store",
            "Content-Disposition": "attachment",
            "X-Content-Type-Options": "nosniff",
        },
    )


async def _decision_view(db: AsyncSession, decision) -> ReviewDecision | None:
    if decision is None:
        return None
    evidence_ids = await bundle_evidence_ids(db, decision.evidence_bundle_id)
    return ReviewDecision(
        decision_id=decision.id,
        outcome=decision.outcome,
        actor_user_id=decision.actor_user_id,
        reason=decision.reason,
        risk_reasons=getattr(decision, "risk_reasons", []),
        evidence_ids=evidence_ids,
        decided_at=decision.decided_at,
    )


@router.get("/manager/lots/{lot_id}", tags=["catalogue review"], responses=READ_ERRORS)
async def review_lot(lot_id: UUID, store_id: UUID, actor: Actor, db: Db) -> LotReview:
    await authorize(db, actor, store_id, PermissionCode.LOT_VERIFY)
    lot, _, _ = await lot_details(db, store_id, lot_id)
    assembly = await assembly_review(db, lot, actor.user_id)
    if assembly:
        ids = {s.product_version_id for s in assembly.sources}
        versions = await db.scalars(select(ProductVersion).where(ProductVersion.id.in_(ids)))
        names = {v.id: v.catalogue_name for v in versions}
        for source in assembly.sources:
            source.name = names[source.product_version_id]
    return LotReview(
        assembly=assembly,
        lot_id=lot.id,
        product_version_id=lot.product_version_id,
        status=lot.status,
        blocked_cause=lot.blocked_cause,
        authenticity=await _decision_view(db, await lot_decision(db, lot.id)),
    )


@router.get("/manager/review-queue", tags=["catalogue review"], responses=READ_ERRORS)
async def review_queue(
    store_id: UUID,
    actor: Actor,
    db: Db,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
    include_superseded: bool = False,
    q: Annotated[str, Query(max_length=100)] = "",
    sort_by: Literal["name", "version"] | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
) -> ReviewPage:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    scoped = union(
        select(ProductVersionOrigin.product_version_id).where(
            ProductVersionOrigin.store_id == store_id,
            ProductVersionOrigin.product_version_id.not_in(withdrawn_only_versions(store_id)),
        ),
        received_versions(store_id),
        submitted_versions(store_id),
    )
    stmt = (
        select(ProductVersion.id)
        .join(Sku, Sku.id == ProductVersion.sku_id)
        .where(ProductVersion.id.in_(scoped), Sku.is_active)
    )
    superseded = superseded_correction_versions(store_id)
    if not include_superseded:
        stmt = stmt.where(ProductVersion.id.not_in(superseded))
    if q.strip():
        term = q.strip()
        stmt = stmt.where(
            or_(
                ProductVersion.name.icontains(term, autoescape=True),
                ProductVersion.brand.icontains(term, autoescape=True),
                Sku.sku_code.icontains(term, autoescape=True),
                select(SkuBarcode.id)
                .where(
                    SkuBarcode.sku_id == ProductVersion.sku_id,
                    SkuBarcode.retired_at.is_(None),
                    SkuBarcode.normalized_code.icontains(term, autoescape=True),
                )
                .exists(),
            )
        )
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = ProductVersion.version if sort_by == "version" else ProductVersion.name
        stmt = stmt.order_by(
            (col.asc() if direction == "asc" else col.desc()).nulls_last(), ProductVersion.id
        ).offset(offset)
    else:
        if after is not None:
            stmt = stmt.where(ProductVersion.id > after)
        stmt = stmt.order_by(ProductVersion.id)
    ids = list(await db.scalars(stmt.limit(limit + 1)))
    historical = set(await db.scalars(superseded)) if include_superseded else set()
    entries = []
    now = datetime.now(UTC)
    for version_id in ids[:limit]:
        version = await db.get(ProductVersion, version_id)
        listing = await store_listing(db, store_id, version.sku_id)
        issues, _ = await publication_status(db, store_id, version, listing, at=now)
        decision = await approval(db, store_id, version_id)
        correcting = await correction_in_progress(db, store_id, version_id)
        sku = await db.get(Sku, version.sku_id)
        entries.append(
            ReviewItem(
                correction_in_progress=correcting,
                review_status=("OFFER_DRAFT" if issues else "PUBLISHED")
                if store_offer(sku)
                else "AWAITING_RECEIVER"
                if correcting
                else (
                    decision.outcome
                    if decision and decision.outcome != "CORRECTION_REQUESTED"
                    else "PENDING"
                ),
                version=version.version,
                superseded=version.id in historical,
                product_version_id=version.id,
                sku_id=version.sku_id,
                product_type=sku.product_type,
                name=version.catalogue_name,
                approval=await _decision_view(db, decision),
                authenticity=await _decision_view(
                    db, await product_decision(db, store_id, version_id)
                ),
                listing_revision=listing.revision if listing else 0,
                ineligibility=issues,
            )
        )
    return ReviewPage(items=entries, next_after=ids[limit - 1] if len(ids) > limit else None)


@router.post(
    "/manager/stores/{store_id}/combo-recipes", tags=["catalogue review"], responses=WRITE_ERRORS
)
async def create_combo_draft(
    store_id: UUID, body: RecipeCreate, key: RequestId, actor: Actor, db: Db
) -> RecipeResult:
    await authorize(db, actor, store_id, PermissionCode.STORE_PUBLISH)
    command = await claim(
        db, actor.user_id, key, f"combo-create:{store_id}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return RecipeResult.model_validate(command.result)
    result = await create_recipe(db, store_id, body, actor.user_id, key)
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result


@router.post(
    "/manager/products/{version_id}/combo-recipe", tags=["catalogue review"], responses=WRITE_ERRORS
)
async def edit_combo_draft(
    version_id: UUID, body: RecipeEdit, key: RequestId, actor: Actor, db: Db
) -> RecipeResult:
    await authorize(db, actor, body.store_id, PermissionCode.STORE_PUBLISH)
    command = await claim(
        db, actor.user_id, key, f"combo-edit:{version_id}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return RecipeResult.model_validate(command.result)
    version = await scoped_version(db, body.store_id, version_id)
    result = await update_recipe(
        db, body.store_id, version, body, body.expected_revision, actor.user_id, key
    )
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result


@router.get("/manager/products/{version_id}", tags=["catalogue review"], responses=READ_ERRORS)
async def review_product(version_id: UUID, store_id: UUID, actor: Actor, db: Db) -> ProductReview:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    version = await scoped_version(db, store_id, version_id)
    listing = await store_listing(db, store_id, version.sku_id)
    reasons, _ = await publication_status(db, store_id, version, listing, at=datetime.now(UTC))
    _, policy, label = await assess_version(db, version)
    lots = await version_lot_ids(db, store_id, version_id, limit=101)
    scoped = union(
        select(ProductVersionOrigin.product_version_id).where(
            ProductVersionOrigin.store_id == store_id,
            ProductVersionOrigin.product_version_id.not_in(withdrawn_only_versions(store_id)),
        ),
        received_versions(store_id),
        submitted_versions(store_id),
    )
    versions = await db.scalars(
        select(ProductVersion)
        .where(ProductVersion.sku_id == version.sku_id, ProductVersion.id.in_(scoped))
        .order_by(ProductVersion.version.desc())
        .limit(50)
    )
    barcodes = await db.scalars(
        select(SkuBarcode)
        .where(SkuBarcode.sku_id == version.sku_id)
        .order_by(SkuBarcode.retired_at.asc().nulls_first(), SkuBarcode.normalized_code)
        .limit(50)
    )
    sku = await db.get(Sku, version.sku_id)
    price = await current_price(db, listing, version.id, datetime.now(UTC)) if listing else None
    superseded = superseded_correction_versions(store_id).subquery()
    decision = await approval(db, store_id, version_id)
    correcting = await correction_in_progress(db, store_id, version_id)
    components = (
        await db.execute(
            select(SkuComboComponent, Sku.sku_code)
            .join(Sku, Sku.id == SkuComboComponent.component_sku_id)
            .where(SkuComboComponent.combo_sku_id == sku.id)
            .order_by(Sku.sku_code)
        )
    ).all()
    managed = store_offer(sku)
    offers = await component_offers(db, store_id, sku, datetime.now(UTC)) if managed else []
    if managed and len(offers) == 1:
        label = offers[0][1].item.label
    return ProductReview(
        manager_offer=managed,
        offer_available=min(
            (offer.item.available // row.quantity for row, offer in offers), default=0
        ),
        offer_products=[
            f"{row.quantity} × {offer.item.name}"
            + (f" ({row.free_quantity} free)" if row.free_quantity else "")
            for row, offer in offers
        ],
        offer_price_paise=(
            sum(
                (row.quantity - row.free_quantity) * offer.item.price_paise for row, offer in offers
            )
            if offers
            else None
        ),
        product_type=sku.product_type,
        combo_revision=sku.combo_revision,
        combo_tax_mode=sku.combo_tax_mode,
        combo_tax_review_ref=sku.combo_tax_review_ref,
        combo_recipe_editable=(
            sku.product_type != "MANUFACTURER_COMBO"
            and await recipe_editable(db, store_id, version)
        ),
        combo_components=[
            ComboComponentView(
                sku_id=row.component_sku_id,
                sku_code=code,
                quantity=row.quantity,
                free_quantity=row.free_quantity,
            )
            for row, code in components
        ],
        correction_in_progress=correcting,
        review_status=("OFFER_DRAFT" if reasons else "PUBLISHED")
        if managed
        else "AWAITING_RECEIVER"
        if correcting
        else (
            decision.outcome
            if decision and decision.outcome != "CORRECTION_REQUESTED"
            else "PENDING"
        ),
        superseded=bool(
            await db.scalar(
                select(superseded.c.submitted_version_id).where(
                    superseded.c.submitted_version_id == version.id
                )
            )
        ),
        missing_label_fields=missing_label_fields(label, policy) if label and not managed else [],
        required_label_fields=required_label_fields(label.is_packaged_food, policy)
        if label and not managed
        else {},
        current_price=CurrentPriceView(
            id=price.id,
            price_paise=price.price_paise,
            starts_at=price.starts_at,
            ends_at=price.ends_at,
        )
        if price
        else None,
        product_version_id=version_id,
        sku_id=version.sku_id,
        name=version.catalogue_name,
        label=label,
        sku_code=sku.sku_code,
        label_version_id=version.label_version_id,
        version=version.version,
        mrp_paise=sum(row.quantity * offer.item.mrp_paise for row, offer in offers)
        if offers
        else version.mrp_paise,
        brand=version.catalogue_brand,
        variant=version.catalogue_variant,
        category_id=COMBO_CATEGORY_ID if custom_offer(sku) else version.category_id,
        tax_classification_id=None if custom_offer(sku) else version.tax_classification_id,
        versions=[VersionReference.model_validate(item) for item in versions],
        barcodes=[ReviewBarcode.model_validate(item) for item in barcodes],
        contributor_ids=sorted(await version_contributors(db, version)),
        lot_ids=lots[:100],
        more_lots=len(lots) > 100,
        listing_revision=listing.revision if listing else 0,
        approval=await _decision_view(db, await approval(db, store_id, version_id)),
        authenticity=await _decision_view(db, await product_decision(db, store_id, version_id)),
        ineligibility=reasons,
    )


@router.get("/manager/stores/{store_id}/catalogue/reference/{kind}", responses=READ_ERRORS)
async def catalogue_reference(
    store_id: UUID,
    kind: Literal["categories", "suppliers", "tax", "versions", "skus"],
    db: Db,
    actor: Actor,
    q: Annotated[str, Query(max_length=100)] = "",
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> list[ReceivingChoice]:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    if kind == "suppliers":
        return await receiving_suppliers(db, q.strip(), limit)
    if kind in {"versions", "skus"}:
        scope = union(
            select(ProductVersionOrigin.product_version_id).where(
                ProductVersionOrigin.store_id == store_id,
                ProductVersionOrigin.product_version_id.not_in(withdrawn_only_versions(store_id)),
            ),
            received_versions(store_id),
            submitted_versions(store_id),
        )
        statement = (
            select(ProductVersion.id, ProductVersion.name, Sku.sku_code)
            if kind == "versions"
            else select(Sku.id, Sku.sku_code, Sku.sku_code).distinct()
        )
        statement = (
            statement.select_from(ProductVersion)
            .join(
                Sku,
                Sku.id == ProductVersion.sku_id,
            )
            .where(ProductVersion.id.in_(scope), Sku.is_active)
        )
        if q.strip():
            statement = statement.where(
                ProductVersion.name.icontains(q.strip(), autoescape=True)
                | Sku.sku_code.icontains(q.strip(), autoescape=True)
            )
        statement = statement.order_by(
            Sku.sku_code, ProductVersion.id if kind == "versions" else Sku.id
        )
        return [
            ReceivingChoice(id=key, label=label, detail=code if label != code else "")
            for key, label, code in await db.execute(statement.limit(limit))
        ]
    return await receiving_classifications(db, tax=kind == "tax", search=q.strip(), limit=limit)


async def _start_catalogue_read(db: AsyncSession, store_id: UUID) -> None:
    await db.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY"))
    if not await is_active_store(db, store_id):
        raise CommandProblem(404, "STORE_NOT_FOUND")


async def _start_combined_read(db: AsyncSession) -> None:
    await db.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY"))


async def _published_media_pairs(
    db: AsyncSession, version_ids: set[UUID]
) -> set[tuple[UUID, UUID]]:
    if not version_ids:
        return set()
    rows = (
        await db.execute(
            select(ProductMedia.store_id, ProductMedia.version_id).where(
                ProductMedia.version_id.in_(version_ids),
                ProductMedia.state == "PUBLISHED",
            )
        )
    ).all()
    return {(store_id, version_id) for store_id, version_id in rows}


def _merge_combined_offers(
    offers: list[CatalogueItem], *, media_pairs: set[tuple[UUID, UUID]]
) -> CatalogueItem:
    representative = min(
        offers,
        key=lambda item: (
            0 if (item.store_id, item.product_version_id) in media_pairs else 1,
            item.price_paise,
            str(item.store_id or ""),
        ),
    )
    total_available = min(sum(item.available for item in offers), 2_147_483_647)
    return representative.model_copy(update={"available": total_available})


class PublicCategory(BaseModel):
    id: UUID
    name: str
    parent_id: UUID | None
    image_checksum: str | None = None
    icon_key: str | None = None
    display_order: int | None = None


def _catalogue_category():
    # Pre-existing versions are immutable and may still reference a grocery category.
    custom = (
        select(Sku.id)
        .where(
            Sku.product_type == "CUSTOM_COMBO",
            Sku.combo_revision > 0,
            Sku.sku_code.startswith("COMBO-"),
        )
        .correlate(None)
    )
    return case(
        (ProductVersion.sku_id.in_(custom), COMBO_CATEGORY_ID), else_=ProductVersion.category_id
    )


def _category_branch(category_id: UUID):
    branch = (
        select(Category.id)
        .where(Category.id == category_id, Category.is_active)
        .cte(recursive=True)
    )
    return branch.union(
        select(Category.id)
        .join(branch, Category.parent_id == branch.c.id)
        .where(Category.is_active)
    )


@router.get("/catalogue/categories", tags=["customer catalogue"], responses={404: READ_ERRORS[404]})
async def public_categories(db: Db, store_id: UUID | None = None) -> list[PublicCategory]:
    if store_id is not None:
        await _start_catalogue_read(db, store_id)
    else:
        await _start_combined_read(db)
    now = datetime.now(UTC)
    categories = {
        category.id: category
        for category in await db.scalars(select(Category).where(Category.is_active))
    }
    visible: set[UUID] = set()
    after_sku: UUID | None = None
    after_store: UUID | None = None
    while True:
        query = (
            select(StoreListing, ProductVersion, _catalogue_category())
            .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
            .join(Store, Store.id == StoreListing.store_id)
            .where(Store.is_active, StoreListing.enabled)
            .order_by(StoreListing.sku_id, StoreListing.store_id)
            .limit(100)
        )
        if store_id is not None:
            query = query.where(StoreListing.store_id == store_id)
        if after_sku is not None and after_store is not None:
            query = query.where(
                or_(
                    StoreListing.sku_id > after_sku,
                    (StoreListing.sku_id == after_sku) & (StoreListing.store_id > after_store),
                )
            )
        batch = (await db.execute(query)).all()
        for listing, version, category in batch:
            if category in visible or category not in categories:
                continue
            _, item = await publication_status(db, listing.store_id, version, listing, at=now)
            if item:
                parent = item.category_id
                while parent in categories and parent not in visible:
                    visible.add(parent)
                    parent = categories[parent].parent_id
        if len(batch) < 100:
            break
        after_sku = batch[-1][0].sku_id
        after_store = batch[-1][0].store_id
    return [
        PublicCategory(
            id=row.id,
            name=row.name,
            parent_id=row.parent_id if row.parent_id in visible else None,
            image_checksum=row.image_checksum,
            icon_key=row.icon_key,
            display_order=row.display_order,
        )
        for row in sorted(
            (categories[key] for key in visible), key=lambda item: (item.name.casefold(), item.id)
        )
    ]


class FeedCursor(BaseModel):
    score: int = Field(ge=0, le=4000)
    sku: UUID


class RankedFeedRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    store_id: UUID | None = None
    sku_scores: dict[UUID, Annotated[int, Field(ge=0, le=2000)]] = Field(
        default_factory=dict, max_length=64
    )
    category_scores: dict[UUID, Annotated[int, Field(ge=0, le=2000)]] = Field(
        default_factory=dict, max_length=64
    )
    after: str | None = Field(default=None, max_length=48)
    limit: int = Field(default=12, ge=1, le=24)


class RankedFeedPage(BaseModel):
    items: list[CatalogueItem]
    next_after: str | None


def _feed_cursor(value: str | None) -> FeedCursor | None:
    if value is None:
        return None
    try:
        score, sku = value.split(":", 1)
        return FeedCursor(score=int(score), sku=UUID(sku))
    except ValueError:
        raise CommandProblem(422, "INVALID_FEED_CURSOR") from None


@router.post("/catalogue/feed", tags=["customer catalogue"], responses={404: READ_ERRORS[404]})
async def ranked_feed(body: RankedFeedRequest, db: Db) -> RankedFeedPage:
    # Scores are supplied by the customer app for this read only. No behavioural
    # records or private customer identifiers are persisted by this endpoint.
    cursor = _feed_cursor(body.after)
    store_id = body.store_id
    if store_id is not None:
        await _start_catalogue_read(db, store_id)
    else:
        await _start_combined_read(db)
    sku_score = (
        case(body.sku_scores, value=StoreListing.sku_id, else_=0) if body.sku_scores else literal(0)
    )
    category_score = (
        case(body.category_scores, value=_catalogue_category(), else_=0)
        if body.category_scores
        else literal(0)
    )
    ranked_query = (
        select(
            StoreListing.sku_id.label("sku"), func.max(sku_score + category_score).label("score")
        )
        .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
        .join(Store, Store.id == StoreListing.store_id)
        .where(StoreListing.enabled, Store.is_active)
        .group_by(StoreListing.sku_id)
    )
    if store_id is not None:
        ranked_query = ranked_query.where(StoreListing.store_id == store_id)
    ranked = ranked_query.subquery()
    now = datetime.now(UTC)
    items: list[CatalogueItem] = []
    last: FeedCursor | None = None
    while True:
        query = select(ranked.c.sku, ranked.c.score)
        if cursor is not None:
            query = query.where(
                or_(
                    ranked.c.score < cursor.score,
                    and_(ranked.c.score == cursor.score, ranked.c.sku > cursor.sku),
                )
            )
        batch = (
            await db.execute(query.order_by(ranked.c.score.desc(), ranked.c.sku).limit(50))
        ).all()
        if not batch:
            break
        ids = [row.sku for row in batch]
        listing_query = (
            select(StoreListing, ProductVersion)
            .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
            .join(Store, Store.id == StoreListing.store_id)
            .where(StoreListing.sku_id.in_(ids), Store.is_active, StoreListing.enabled)
            .order_by(StoreListing.sku_id, StoreListing.store_id)
        )
        if store_id is not None:
            listing_query = listing_query.where(StoreListing.store_id == store_id)
        listings = (await db.execute(listing_query)).all()
        media_pairs = (
            await _published_media_pairs(db, {version.id for _, version in listings})
            if store_id is None
            else set()
        )
        offers: dict[UUID, list[CatalogueItem]] = {}
        for listing, version in listings:
            _, item = await publication_status(db, listing.store_id, version, listing, at=now)
            if item and item.available > 0:
                offers.setdefault(item.sku_id, []).append(item)
        for row in batch:
            available = offers.get(row.sku)
            if not available:
                continue
            if len(items) == body.limit:
                assert last is not None
                return RankedFeedPage(items=items, next_after=f"{last.score}:{last.sku}")
            items.append(
                available[0]
                if store_id is not None
                else _merge_combined_offers(available, media_pairs=media_pairs)
            )
            last = FeedCursor(score=row.score, sku=row.sku)
        if len(batch) < 50:
            break
        cursor = FeedCursor(score=batch[-1].score, sku=batch[-1].sku)
    return RankedFeedPage(items=items, next_after=None)


@router.get("/catalogue", tags=["customer catalogue"], responses={404: READ_ERRORS[404]})
async def catalogue(
    db: Db,
    store_id: UUID | None = None,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
    q: Annotated[str, Query(max_length=100)] = "",
    category_id: UUID | None = None,
) -> CataloguePage:
    if store_id is not None:
        await _start_catalogue_read(db, store_id)
    else:
        await _start_combined_read(db)
    items: list[CatalogueItem] = []
    now = datetime.now(UTC)
    if store_id is not None:
        while len(items) <= limit:
            query = (
                select(StoreListing, ProductVersion)
                .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
                .where(StoreListing.store_id == store_id, StoreListing.enabled)
            )
            if q.strip():
                query = query.where(
                    or_(
                        ProductVersion.name.icontains(q.strip(), autoescape=True),
                        ProductVersion.brand.icontains(q.strip(), autoescape=True),
                        ProductVersion.variant.icontains(q.strip(), autoescape=True),
                        select(SkuBarcode.id)
                        .where(
                            SkuBarcode.sku_id == ProductVersion.sku_id,
                            SkuBarcode.retired_at.is_(None),
                            SkuBarcode.normalized_code.icontains(q.strip(), autoescape=True),
                        )
                        .exists(),
                    )
                )
            if category_id:
                query = query.where(
                    _catalogue_category().in_(select(_category_branch(category_id).c.id))
                )
            if after is not None:
                query = query.where(StoreListing.sku_id > after)
            listings = (await db.execute(query.order_by(StoreListing.sku_id).limit(100))).all()
            for listing, version in listings:
                _, entry = await publication_status(db, store_id, version, listing, at=now)
                if entry:
                    items.append(entry)
                    if len(items) > limit:
                        return CataloguePage(
                            items=items[:limit], next_after=items[limit - 1].sku_id
                        )
            if len(listings) < 100:
                break
            after = listings[-1][0].sku_id
        return CataloguePage(items=items, next_after=None)

    while len(items) <= limit:
        sku_query = (
            select(StoreListing.sku_id)
            .distinct()
            .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
            .join(Store, Store.id == StoreListing.store_id)
            .where(Store.is_active, StoreListing.enabled)
        )
        if q.strip():
            sku_query = sku_query.where(
                or_(
                    ProductVersion.name.icontains(q.strip(), autoescape=True),
                    ProductVersion.brand.icontains(q.strip(), autoescape=True),
                    ProductVersion.variant.icontains(q.strip(), autoescape=True),
                    select(SkuBarcode.id)
                    .where(
                        SkuBarcode.sku_id == ProductVersion.sku_id,
                        SkuBarcode.retired_at.is_(None),
                        SkuBarcode.normalized_code.icontains(q.strip(), autoescape=True),
                    )
                    .exists(),
                )
            )
        if category_id:
            sku_query = sku_query.where(
                _catalogue_category().in_(select(_category_branch(category_id).c.id))
            )
        if after is not None:
            sku_query = sku_query.where(StoreListing.sku_id > after)
        batch_skus = list(await db.scalars(sku_query.order_by(StoreListing.sku_id).limit(50)))
        if not batch_skus:
            break
        listings = (
            await db.execute(
                select(StoreListing, ProductVersion)
                .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
                .join(Store, Store.id == StoreListing.store_id)
                .where(
                    StoreListing.sku_id.in_(batch_skus),
                    Store.is_active,
                    StoreListing.enabled,
                )
                .order_by(StoreListing.sku_id, StoreListing.store_id)
            )
        ).all()
        media_pairs = await _published_media_pairs(db, {version.id for _, version in listings})
        by_sku: dict[UUID, list[CatalogueItem]] = {}
        for listing, version in listings:
            _, entry = await publication_status(db, listing.store_id, version, listing, at=now)
            if entry:
                by_sku.setdefault(entry.sku_id, []).append(entry)
        for sku_id in batch_skus:
            offers = by_sku.get(sku_id)
            if not offers:
                continue
            items.append(_merge_combined_offers(offers, media_pairs=media_pairs))
            if len(items) > limit:
                return CataloguePage(items=items[:limit], next_after=items[limit - 1].sku_id)
        if len(batch_skus) < 50:
            break
        after = batch_skus[-1]
    return CataloguePage(items=items, next_after=None)


@router.get(
    "/catalogue/products/{sku_id}", tags=["customer catalogue"], responses={404: READ_ERRORS[404]}
)
async def product_details(sku_id: UUID, db: Db, store_id: UUID | None = None) -> CatalogueItem:
    if store_id is not None:
        await _start_catalogue_read(db, store_id)
        listing = await store_listing(db, store_id, sku_id)
        if listing and listing.enabled:
            version = await db.get(ProductVersion, listing.product_version_id)
            _, entry = await publication_status(
                db, store_id, version, listing, at=datetime.now(UTC)
            )
            if entry:
                return entry
        raise CommandProblem(404, "PRODUCT_NOT_AVAILABLE")

    await _start_combined_read(db)
    now = datetime.now(UTC)
    listings = (
        await db.execute(
            select(StoreListing, ProductVersion)
            .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
            .join(Store, Store.id == StoreListing.store_id)
            .where(
                StoreListing.sku_id == sku_id,
                Store.is_active,
                StoreListing.enabled,
            )
            .order_by(StoreListing.store_id)
        )
    ).all()
    media_pairs = await _published_media_pairs(db, {version.id for _, version in listings})
    offers: list[CatalogueItem] = []
    for listing, version in listings:
        _, entry = await publication_status(db, listing.store_id, version, listing, at=now)
        if entry:
            offers.append(entry)
    if offers:
        return _merge_combined_offers(offers, media_pairs=media_pairs)
    raise CommandProblem(404, "PRODUCT_NOT_AVAILABLE")

from asyncio import timeout
from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, BackgroundTasks, Depends, Query, Response
from pydantic import BaseModel, ConfigDict, Field, JsonValue
from redis.exceptions import RedisError
from sqlalchemy import String, func, literal_column, select
from sqlalchemy.exc import IntegrityError

from app.core.problems import CommandProblem
from app.modules.authenticity.service import product_decision
from app.modules.catalogue.barcodes import BarcodeScheme
from app.modules.catalogue.commands import authorize, claim
from app.modules.catalogue.decisions import approval
from app.modules.catalogue.models import ProductVersion, Sku
from app.modules.catalogue.publication import store_listing
from app.modules.catalogue.publication_models import CategoryPublicationPolicy
from app.modules.catalogue.receiving import product_review_outcome, receiver_classification_labels
from app.modules.catalogue.router import (
    READ_ERRORS,
    WRITE_ERRORS,
    Actor,
    Db,
    RequestId,
    WorkflowRoute,
    _save,
)
from app.modules.catalogue.versions import Text, lock_sku, required_label_fields
from app.modules.identity.authorization import PermissionCode
from app.modules.identity.login_limits import allow_attempts, login_redis
from app.modules.ingestion.drafts import (
    DraftSeed,
    DraftUpdate,
    add_extraction,
    attach,
    audit_draft,
    authorized_draft_evidence,
    bump,
    capture,
    compare,
    confirm,
    create_draft,
    draft_for_store,
    draft_results,
    require_capture,
    required_evidence,
    submit,
    trust,
)
from app.modules.ingestion.evidence import download
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.ingestion.fields import CandidateFields, FieldName
from app.modules.ingestion.lookup import barcode_identity, lookup_barcode
from app.modules.ingestion.models import (
    BarcodeLookup,
    Confirmation,
    Draft,
    DraftEvidence,
    ExtractionRun,
    Observation,
)
from app.modules.ingestion.providers import (
    BarcodeProvider,
    LabelExtractor,
    LookupResult,
    ProviderError,
    get_barcode_providers,
    get_label_extractor,
)
from app.modules.ingestion.review import replaced_draft_ids
from app.modules.inventory.eligibility import has_version_lots

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["product ingestion"],
    responses={
        422: {"model": READ_ERRORS[404]["model"], "description": "Invalid ingestion request"}
    },
)
PREFIX = "/staff/ingestion"
THROTTLE_ERRORS = {
    429: {"model": READ_ERRORS[404]["model"], "description": "Ingestion rate limit exceeded"},
    503: {"model": READ_ERRORS[404]["model"], "description": "A required service is unavailable"},
}
Providers = Annotated[list[BarcodeProvider], Depends(get_barcode_providers)]
Extractor = Annotated[LabelExtractor | None, Depends(get_label_extractor)]


class VersionedAction(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: int = Field(ge=1, strict=True)


class SubmitDraftAction(VersionedAction):
    product_type: Literal["STANDARD", "MANUFACTURER_COMBO"] = "STANDARD"


class LookupRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    store_id: UUID
    scheme: BarcodeScheme
    barcode: str = Field(min_length=1, max_length=64)
    supplier_id: UUID | None = None


class LookupResponse(BaseModel):
    lookup_id: UUID
    normalized_barcode: str
    tier: int
    reasons: list[str]
    results: list[LookupResult]


class DraftView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    store_id: UUID
    created_by: UUID
    client_draft_id: UUID
    scheme: BarcodeScheme
    normalized_barcode: str
    lookup_id: UUID | None
    candidate_sku_id: UUID | None
    candidate_version_id: UUID | None
    supplier_id: UUID | None
    purchase_ref: str | None
    state: Literal["CAPTURE", "REVIEW", "CORRECTION", "SUBMITTED", "ABANDONED"]
    revision: int
    trust_tier: int
    trust_reasons: list[str]
    correction_source_id: UUID | None = None
    correction_reason: str | None = None
    submitted_sku_id: UUID | None
    submitted_version_id: UUID | None
    created_at: datetime
    updated_at: datetime
    submitted_at: datetime | None


class ConfirmationView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    actor_id: UUID
    evidence_id: UUID
    reason: str
    confirmed_at: datetime


class ObservationView(BaseModel):
    id: UUID
    field: FieldName
    value: JsonValue
    source: str
    provider: str | None
    provider_reference: str | None
    extraction_id: UUID | None
    evidence_id: UUID | None
    confidence: int | None
    actor_id: UUID | None
    observed_at: datetime
    confirmed: bool
    confirmation: ConfirmationView | None
    conflicting: bool


class DraftDetails(BaseModel):
    draft: DraftView
    results: list[LookupResult]
    evidence_ids: list[UUID]
    observations: list[ObservationView]
    conflicts: list[FieldName]
    evidence_categories: dict[str, str] = Field(default_factory=dict)
    extraction_statuses: dict[str, str] = Field(default_factory=dict)
    eligible_evidence: dict[str, list[UUID]] = Field(default_factory=dict)
    classification_labels: dict[str, str] = Field(default_factory=dict)
    required_label_fields: dict[str, list[str]] = Field(default_factory=dict)
    correction_stock_received: bool = False


class EvidenceAction(VersionedAction):
    evidence_id: UUID


class ConfirmAction(EvidenceAction):
    observation_id: UUID
    reason: Text


class StateAction(VersionedAction):
    reason: Text


class ExtractionView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    draft_id: UUID
    evidence_id: UUID
    provider: str | None
    status: Literal["SUCCEEDED", "DISABLED", "TIMEOUT", "FAILED"]
    completed_at: datetime


class ExtractionResult(ExtractionView):
    draft_revision: int


class SubmissionResult(BaseModel):
    draft: DraftView
    created_version: bool


class OfflineCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    action: Literal["CREATE"]
    draft: DraftSeed


class OfflineCapture(BaseModel):
    model_config = ConfigDict(extra="forbid")
    action: Literal["CAPTURE"]
    draft_id: UUID
    store_id: UUID
    update: DraftUpdate


class DraftQueue(BaseModel):
    items: list[DraftView]
    next_after: UUID | None


async def _throttle(actor: Actor, store_id: UUID, scope: str, maximum: int) -> None:
    try:
        allowed = await allow_attempts(
            login_redis,
            f"ingestion-{scope}",
            (("actor-store", f"{actor.user_id}:{store_id}", maximum),),
            60,
        )
    except RedisError as error:
        raise CommandProblem(503, "INGESTION_THROTTLE_UNAVAILABLE") from error
    if not allowed:
        raise CommandProblem(429, "INGESTION_RATE_LIMITED")


async def _draft_command(
    db: Db,
    actor: Actor,
    store_id: UUID,
    draft_id: UUID,
    operation: str,
    body: BaseModel,
    key: UUID,
    permission: PermissionCode,
):
    await authorize(db, actor, store_id, permission)
    return await claim(
        db,
        actor.user_id,
        key,
        f"ingestion:{draft_id}:{operation}",
        {"store_id": str(store_id), **body.model_dump(mode="json", exclude_unset=True)},
    )


@router.post(PREFIX + "/barcode-lookups", responses=WRITE_ERRORS | THROTTLE_ERRORS)
async def scan(
    body: LookupRequest, key: RequestId, actor: Actor, db: Db, providers: Providers
) -> LookupResponse:
    await authorize(db, actor, body.store_id, PermissionCode.INGESTION_EDIT)
    code = barcode_identity(body.scheme, body.barcode)
    command = await claim(
        db,
        actor.user_id,
        key,
        "ingestion:barcode",
        body.model_dump(mode="json") | {"barcode": code},
    )
    if command.result is not None:
        return LookupResponse.model_validate(command.result)
    await _throttle(actor, body.store_id, "lookup", 60)
    results = await lookup_barcode(
        db, body.store_id, body.scheme, code, body.supplier_id, providers
    )
    record = BarcodeLookup(
        store_id=body.store_id,
        actor_id=actor.user_id,
        scheme=body.scheme,
        normalized_barcode=code,
        results=[item.model_dump(mode="json") for item in results],
        request_id=key,
    )
    db.add(record)
    await db.flush()
    from app.modules.audit.service import record_event

    record_event(
        db,
        action="ingestion.barcode.lookup",
        outcome="SUCCESS",
        target_type="barcode_lookup",
        target_id=record.id,
        actor_user_id=actor.user_id,
        store_id=body.store_id,
        request_id=key,
        facts={"providers": str(len(results))},
    )
    competing = {}
    for result in results:
        for value in result.fields:
            competing.setdefault(value.field, []).append(value.value)
    tier, reasons = trust(
        results,
        {},
        any(any(value != values[0] for value in values[1:]) for values in competing.values()),
    )
    return await _save(
        db,
        command,
        LookupResponse(
            lookup_id=record.id,
            normalized_barcode=code,
            results=results,
            tier=tier,
            reasons=reasons,
        ),
    )


@router.post(PREFIX + "/drafts", responses=WRITE_ERRORS)
async def create(body: DraftSeed, key: RequestId, actor: Actor, db: Db) -> DraftView:
    await authorize(db, actor, body.store_id, PermissionCode.INGESTION_EDIT)
    canonical = barcode_identity(body.scheme, body.barcode)
    command = await claim(
        db,
        actor.user_id,
        key,
        "ingestion:draft-create",
        body.model_dump(mode="json") | {"barcode": canonical},
    )
    if command.result is not None:
        return DraftView.model_validate(command.result)
    draft = await create_draft(db, body, actor.user_id, key)
    return await _save(db, command, DraftView.model_validate(draft))


class ReceiverDraftView(DraftView):
    review_outcome: str | None
    product_name: str | None = None


@router.get(PREFIX + "/drafts", responses=READ_ERRORS)
async def receiver_drafts(
    store_id: UUID,
    response: Response,
    actor: Actor,
    db: Db,
    limit: Annotated[int, Query(ge=1, le=50)] = 25,
) -> list[ReceiverDraftView]:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    response.headers["Cache-Control"] = "no-store"
    confirmed_name = (
        select(Observation.value.op("#>>", return_type=String())(literal_column("'{}'")))
        .join(Confirmation, Confirmation.observation_id == Observation.id)
        .where(
            Observation.draft_id == Draft.id,
            Observation.store_id == store_id,
            Observation.field == "name",
            Confirmation.draft_id == Draft.id,
            Confirmation.field == "name",
        )
        .order_by(Confirmation.revision.desc(), Confirmation.id.desc())
        .limit(1)
        .correlate(Draft)
        .scalar_subquery()
    )
    rows = await db.execute(
        select(
            Draft,
            product_review_outcome(Draft.submitted_version_id, store_id),
            func.coalesce(ProductVersion.name, confirmed_name),
        )
        .outerjoin(ProductVersion, ProductVersion.id == Draft.submitted_version_id)
        .where(
            Draft.store_id == store_id,
            Draft.created_by == actor.user_id,
            Draft.id.not_in(replaced_draft_ids(store_id)),
            ~select(Sku.id)
            .where(Sku.id == Draft.submitted_sku_id, Sku.is_active.is_(False))
            .exists(),
        )
        .order_by((Draft.state == "CORRECTION").desc(), Draft.updated_at.desc(), Draft.id.desc())
        .limit(limit)
    )
    return [
        ReceiverDraftView(
            **DraftView.model_validate(draft).model_dump(),
            review_outcome=None
            if draft.state == "SUBMITTED"
            and draft.correction_decision_id
            and outcome == "CORRECTION_REQUESTED"
            else outcome,
            product_name=name,
        )
        for draft, outcome, name in rows
    ]


@router.get(PREFIX + "/drafts/{draft_id}", responses=READ_ERRORS)
async def get_draft(draft_id: UUID, store_id: UUID, actor: Actor, db: Db) -> DraftView:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    return DraftView.model_validate(await draft_for_store(db, store_id, draft_id))


@router.get(PREFIX + "/drafts/{draft_id}/comparison", responses=READ_ERRORS)
async def get_comparison(draft_id: UUID, store_id: UUID, actor: Actor, db: Db) -> DraftDetails:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    draft = await draft_for_store(db, store_id, draft_id)
    comparison = await compare(db, draft_id)
    selected = {
        item.id: ConfirmationView.model_validate(confirmed)
        for item, confirmed in comparison.selections.values()
    }
    evidence_rows = (
        await db.execute(
            select(EvidenceObject.id, EvidenceObject.category)
            .join(DraftEvidence, DraftEvidence.evidence_id == EvidenceObject.id)
            .where(DraftEvidence.draft_id == draft_id, EvidenceObject.store_id == store_id)
            .order_by(EvidenceObject.created_at, EvidenceObject.id)
        )
    ).all()
    evidence_ids = [item.id for item in evidence_rows]
    statuses: dict[str, str] = {}
    for evidence_id, status in await db.execute(
        select(ExtractionRun.evidence_id, ExtractionRun.status)
        .where(ExtractionRun.draft_id == draft_id)
        .order_by(ExtractionRun.completed_at, ExtractionRun.id)
    ):
        statuses[str(evidence_id)] = status
    eligible = {
        field: [item.id for item in evidence_rows if item.category in required_evidence(field)]
        for field in {item.field for item in comparison.observations}
    }
    classification_labels = await receiver_classification_labels(
        db,
        draft.supplier_id,
        {UUID(str(item.value)) for item in comparison.observations if item.field == "category_id"},
        {
            UUID(str(item.value))
            for item in comparison.observations
            if item.field == "tax_classification_id"
        },
    )

    def observed(field):
        if field in comparison.selections:
            return comparison.selections[field][0].value
        return next((o.value for o in reversed(comparison.observations) if o.field == field), None)

    category = observed("category_id")
    policy = await db.get(CategoryPublicationPolicy, UUID(str(category))) if category else None
    required = required_label_fields(observed("is_packaged_food") is True, policy)
    prior_stock = bool(
        draft.correction_decision_id
        and (draft.submitted_version_id or draft.candidate_version_id)
        and await has_version_lots(
            db, store_id, draft.submitted_version_id or draft.candidate_version_id
        )
    )
    return DraftDetails(
        correction_stock_received=prior_stock,
        required_label_fields=required,
        draft=DraftView.model_validate(draft),
        results=await draft_results(db, draft),
        evidence_ids=evidence_ids,
        evidence_categories={str(item.id): item.category for item in evidence_rows},
        extraction_statuses=statuses,
        eligible_evidence=eligible,
        classification_labels=classification_labels,
        observations=[
            ObservationView(
                id=item.id,
                field=item.field,
                value=item.value,
                source=item.source,
                provider=item.provider,
                provider_reference=item.provider_reference,
                extraction_id=item.extraction_id,
                evidence_id=item.evidence_id,
                confidence=item.confidence,
                actor_id=item.actor_id,
                observed_at=item.observed_at,
                confirmed=item.id in selected,
                confirmation=selected.get(item.id),
                conflicting=item.field in comparison.conflicts,
            )
            for item in comparison.observations
        ],
        conflicts=sorted(comparison.conflicts),
    )


@router.patch(PREFIX + "/drafts/{draft_id}", responses=WRITE_ERRORS)
async def update_draft(
    draft_id: UUID, store_id: UUID, body: DraftUpdate, key: RequestId, actor: Actor, db: Db
) -> DraftView:
    command = await _draft_command(
        db, actor, store_id, draft_id, "capture", body, key, PermissionCode.INGESTION_EDIT
    )
    if command.result is not None:
        return DraftView.model_validate(command.result)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    await capture(db, draft, body, actor.user_id, key)
    return await _save(db, command, DraftView.model_validate(draft))


@router.post(PREFIX + "/sync", responses=WRITE_ERRORS)
async def sync(
    body: Annotated[OfflineCreate | OfflineCapture, Field(discriminator="action")],
    key: RequestId,
    actor: Actor,
    db: Db,
) -> DraftView:
    if isinstance(body, OfflineCreate):
        return await create(body.draft, key, actor, db)
    return await update_draft(body.draft_id, body.store_id, body.update, key, actor, db)


@router.post(PREFIX + "/drafts/{draft_id}/evidence", responses=WRITE_ERRORS)
async def attach_evidence(
    draft_id: UUID, store_id: UUID, body: EvidenceAction, key: RequestId, actor: Actor, db: Db
) -> DraftView:
    command = await _draft_command(
        db, actor, store_id, draft_id, "attach", body, key, PermissionCode.INGESTION_EDIT
    )
    if command.result is not None:
        return DraftView.model_validate(command.result)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    await attach(db, draft, actor, body.evidence_id, key)
    return await _save(db, command, DraftView.model_validate(draft))


@router.post(PREFIX + "/drafts/{draft_id}/extractions", responses=WRITE_ERRORS | THROTTLE_ERRORS)
async def extract(
    draft_id: UUID,
    store_id: UUID,
    body: EvidenceAction,
    key: RequestId,
    actor: Actor,
    db: Db,
    extractor: Extractor,
) -> ExtractionResult:
    command = await _draft_command(
        db, actor, store_id, draft_id, "extract", body, key, PermissionCode.INGESTION_EDIT
    )
    if command.result is not None:
        return ExtractionResult.model_validate(command.result)
    await _throttle(actor, store_id, "extract", 12)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    require_capture(draft)
    evidence = await authorized_draft_evidence(db, draft, actor, body.evidence_id, attached=True)
    state = "DISABLED"
    suggestions = []
    if extractor is not None:
        content = await download(evidence)
        timeout_seconds = float(getattr(extractor, "timeout_seconds", 5.0))
        try:
            async with timeout(timeout_seconds):
                suggestions = CandidateFields(
                    fields=await extractor.extract(content, evidence.content_type)
                ).fields
        except TimeoutError:
            state = "TIMEOUT"
        except (ValueError, ProviderError):
            state = "FAILED"
        else:
            state = "SUCCEEDED"
    bump(draft)
    run = ExtractionRun(
        draft_id=draft_id,
        evidence_id=evidence.id,
        request_id=key,
        actor_id=actor.user_id,
        provider=extractor.name if extractor else None,
        status=state,
        completed_at=datetime.now(UTC),
    )
    db.add(run)
    await db.flush()
    if extractor and suggestions:
        await add_extraction(db, draft, suggestions, extractor.name, evidence.id, run.id)
    audit_draft(db, draft, actor.user_id, key, "extract", run_id=str(run.id), status=state)
    return await _save(
        db,
        command,
        ExtractionResult(
            **ExtractionView.model_validate(run).model_dump(),
            draft_revision=draft.revision,
        ),
    )


@router.get(PREFIX + "/drafts/{draft_id}/extractions/{run_id}", responses=READ_ERRORS)
async def get_extraction(
    draft_id: UUID, run_id: UUID, store_id: UUID, actor: Actor, db: Db
) -> ExtractionView:
    await authorize(db, actor, store_id, PermissionCode.INGESTION_EDIT)
    await draft_for_store(db, store_id, draft_id)
    run = await db.get(ExtractionRun, run_id)
    if run is None or run.draft_id != draft_id:
        raise CommandProblem(404, "EXTRACTION_NOT_FOUND")
    return ExtractionView.model_validate(run)


async def _confirm(
    draft_id: UUID,
    store_id: UUID,
    body: ConfirmAction,
    key: UUID,
    actor: Actor,
    db: Db,
    *,
    resolve: bool,
) -> DraftView:
    operation = "resolve" if resolve else "confirm"
    command = await _draft_command(
        db, actor, store_id, draft_id, operation, body, key, PermissionCode.RECEIPT_SUBMIT
    )
    if command.result is not None:
        return DraftView.model_validate(command.result)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    await confirm(
        db, draft, actor, body.observation_id, body.evidence_id, body.reason, key, resolve=resolve
    )
    return await _save(db, command, DraftView.model_validate(draft))


@router.post(PREFIX + "/drafts/{draft_id}/confirmations", responses=WRITE_ERRORS)
async def confirm_field(
    draft_id: UUID, store_id: UUID, body: ConfirmAction, key: RequestId, actor: Actor, db: Db
) -> DraftView:
    return await _confirm(draft_id, store_id, body, key, actor, db, resolve=False)


@router.post(PREFIX + "/drafts/{draft_id}/conflicts/resolve", responses=WRITE_ERRORS)
async def resolve_field(
    draft_id: UUID, store_id: UUID, body: ConfirmAction, key: RequestId, actor: Actor, db: Db
) -> DraftView:
    return await _confirm(draft_id, store_id, body, key, actor, db, resolve=True)


@router.post(PREFIX + "/drafts/{draft_id}/workflow/{action}", responses=WRITE_ERRORS)
async def workflow(
    draft_id: UUID,
    store_id: UUID,
    action: Literal["request-review", "request-correction", "abandon"],
    body: StateAction,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> DraftView:
    permission = (
        PermissionCode.PRODUCT_APPROVE
        if action == "request-correction"
        else PermissionCode.INGESTION_EDIT
    )
    command = await _draft_command(db, actor, store_id, draft_id, action, body, key, permission)
    if command.result is not None:
        return DraftView.model_validate(command.result)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    allowed, destination = {
        "request-review": (("CAPTURE", "CORRECTION"), "REVIEW"),
        "request-correction": (("REVIEW",), "CORRECTION"),
        "abandon": (("CAPTURE", "REVIEW", "CORRECTION", "SUBMITTED"), "ABANDONED"),
    }[action]
    if draft.state not in allowed:
        raise CommandProblem(409, "DRAFT_STATE_CONFLICT", draft.state)
    if action == "abandon":
        if draft.created_by != actor.user_id:
            raise CommandProblem(403, "DRAFT_OWNER_REQUIRED")
        if draft.correction_decision_id and draft.state != "SUBMITTED":
            raise CommandProblem(409, "CORRECTION_CANNOT_BE_ABANDONED")
        if draft.state == "SUBMITTED":
            version_id = draft.submitted_version_id
            sku_id = draft.submitted_sku_id
            if version_id is None or sku_id is None:
                raise CommandProblem(409, "DRAFT_STATE_CONFLICT")
            await lock_sku(db, sku_id)
            if (
                await approval(db, store_id, version_id) is not None
                or await product_decision(db, store_id, version_id) is not None
            ):
                raise CommandProblem(409, "WITHDRAWAL_MANAGER_DECISION")
            if await has_version_lots(db, store_id, version_id):
                raise CommandProblem(409, "WITHDRAWAL_STOCK_RECEIVED")
            # Even an unpublished listing/price configuration is Manager activity.
            if await store_listing(db, store_id, sku_id) is not None:
                raise CommandProblem(409, "WITHDRAWAL_MANAGER_DECISION")
    bump(draft)
    draft.state = destination
    if action == "request-correction":
        draft.correction_reason = body.reason
    audit_draft(db, draft, actor.user_id, key, action, reason=body.reason)
    return await _save(db, command, DraftView.model_validate(draft))


@router.post(PREFIX + "/drafts/{draft_id}/submit", responses=WRITE_ERRORS)
async def submit_draft(
    draft_id: UUID,
    store_id: UUID,
    body: SubmitDraftAction,
    key: RequestId,
    actor: Actor,
    db: Db,
    background_tasks: BackgroundTasks,
) -> SubmissionResult:
    command = await _draft_command(
        db, actor, store_id, draft_id, "submit", body, key, PermissionCode.RECEIPT_SUBMIT
    )
    if command.result is not None:
        return SubmissionResult.model_validate(command.result)
    draft = await draft_for_store(db, store_id, draft_id, body.expected_revision)
    try:
        created = await submit(
            db,
            draft,
            actor.user_id,
            key,
            manufacturer_pack=body.product_type == "MANUFACTURER_COMBO",
        )
        if draft.scheme == "GTIN":
            from app.modules.catalogue.image_discovery import warm_discovery
            from app.modules.catalogue.marketing_commons import query_for as commons_query_for
            from app.modules.catalogue.marketing_web import query_for
            from app.modules.catalogue.models import ProductLabelVersion

            version = await db.get(ProductVersion, draft.submitted_version_id)
            label = await db.get(ProductLabelVersion, version.label_version_id) if version else None
            background_tasks.add_task(
                warm_discovery,
                draft.normalized_barcode,
                "food" if label and label.is_packaged_food else "beauty",
                query_for(version, draft.normalized_barcode) if version else "",
                commons_query_for(version) if version else "",
            )
        return await _save(
            db,
            command,
            SubmissionResult(draft=DraftView.model_validate(draft), created_version=created),
        )
    except IntegrityError as error:
        if getattr(error.orig, "sqlstate", "") == "23505":
            raise CommandProblem(409, "CATALOGUE_IDENTITY_CONFLICT") from error
        raise


@router.get("/manager/ingestion/drafts", responses=READ_ERRORS)
async def manager_drafts(
    store_id: UUID,
    actor: Actor,
    db: Db,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
    include_superseded: bool = False,
) -> DraftQueue:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    query = select(Draft).where(
        Draft.store_id == store_id,
        Draft.state.in_(("REVIEW", "CORRECTION", "SUBMITTED")),
        ~select(Sku.id).where(Sku.id == Draft.submitted_sku_id, Sku.is_active.is_(False)).exists(),
    )
    if not include_superseded:
        query = query.where(Draft.id.not_in(replaced_draft_ids(store_id)))
    if after:
        query = query.where(Draft.id > after)
    drafts = (await db.scalars(query.order_by(Draft.id).limit(limit + 1))).all()
    return DraftQueue(
        items=[DraftView.model_validate(item) for item in drafts[:limit]],
        next_after=drafts[limit - 1].id if len(drafts) > limit else None,
    )

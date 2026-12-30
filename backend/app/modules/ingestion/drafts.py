import json
from collections import defaultdict
from dataclasses import dataclass
from datetime import UTC, datetime
from hashlib import sha256
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, ValidationError
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.barcodes import BarcodeScheme
from app.modules.catalogue.intake import (
    intake_snapshot,
    intake_versions,
    materialize,
    overwrite_pending,
)
from app.modules.catalogue.receiving import supplier_exists
from app.modules.catalogue.versions import VersionContent, lock_sku
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.ingestion.evidence import EvidenceCategory, evidence_for_store
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.ingestion.fields import DECLARATION_FIELDS, LOT_FIELDS, MATCH_FIELDS, FieldValue
from app.modules.ingestion.lookup import barcode_identity, lock_identity, snapshot_fields
from app.modules.ingestion.models import (
    BarcodeLookup,
    Confirmation,
    Draft,
    DraftEvidence,
    Observation,
)
from app.modules.ingestion.providers import LookupResult, result
from app.modules.ingestion.suppliers import supplier_issues

PurchaseRef = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]


class DraftSeed(BaseModel):
    model_config = ConfigDict(extra="forbid")
    store_id: UUID
    client_draft_id: UUID
    scheme: BarcodeScheme
    barcode: str = Field(min_length=1, max_length=64)
    lookup_id: UUID | None = None
    candidate_version_id: UUID | None = None
    supplier_id: UUID | None = None
    purchase_ref: PurchaseRef | None = None


class DraftUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: int = Field(ge=1, strict=True)
    fields: list[FieldValue] = Field(default_factory=list, max_length=40)
    supplier_id: UUID | None = None
    purchase_ref: PurchaseRef | None = None


@dataclass
class Comparison:
    observations: list[Observation]
    selections: dict[str, tuple[Observation, Confirmation]]
    conflicts: dict[str, list[Observation]]


def _canonical(value: object) -> str:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def trust(
    results: list[LookupResult], fields: dict[str, object], conflicts: bool
) -> tuple[int, list[str]]:
    approved_results = [
        item for item in results if item.status == "MATCH" and item.source == "APPROVED"
    ]
    if conflicts:
        return 3, ["CONFLICTING_VALUES"]
    if approved_results:
        original = {item.field: item.value for item in approved_results[0].fields}
        if all(
            value == original.get(key) for key, value in fields.items() if key not in LOT_FIELDS
        ):
            return 1, ["INTERNAL_APPROVED_MATCH"]
    for candidate in results:
        if (
            candidate.status == "MATCH"
            and candidate.trusted
            and candidate.source in ("PROVIDER", "SUPPLIER")
        ):
            values = {field.field: field.value for field in candidate.fields}
            if MATCH_FIELDS <= values.keys() and all(
                fields.get(key) == values[key] for key in MATCH_FIELDS
            ):
                return 2, ["TRUSTED_SOURCE_CORROBORATED_BY_LABEL"]
    if any(item.status == "MATCH" for item in results):
        return 3, ["SOURCE_OR_LABEL_REVIEW_REQUIRED"]
    return 4, ["MANUAL_CAPTURE_REQUIRED"]


def audit_draft(
    db: AsyncSession, draft: Draft, actor_id: UUID, request_id: UUID, action: str, **facts
) -> None:
    record_event(
        db,
        action=f"ingestion.draft.{action}",
        outcome="SUCCESS",
        target_type="ingestion_draft",
        target_id=draft.id,
        actor_user_id=actor_id,
        store_id=draft.store_id,
        request_id=request_id,
        facts={"revision": str(draft.revision), "state": draft.state, **facts},
    )


async def draft_for_store(
    db: AsyncSession,
    store_id: UUID,
    draft_id: UUID,
    revision: int | None = None,
) -> Draft:
    statement = select(Draft).where(Draft.id == draft_id, Draft.store_id == store_id)
    if revision is not None:
        statement = statement.with_for_update().execution_options(populate_existing=True)
    draft = await db.scalar(statement)
    if draft is None:
        raise CommandProblem(404, "DRAFT_NOT_FOUND")
    if revision is not None and revision != draft.revision:
        raise CommandProblem(409, "REVISION_CONFLICT", str(draft.revision))
    return draft


def require_capture(draft: Draft) -> None:
    if draft.state not in ("CAPTURE", "CORRECTION"):
        raise CommandProblem(409, "DRAFT_STATE_CONFLICT", draft.state)


def bump(draft: Draft) -> None:
    draft.revision += 1
    draft.updated_at = datetime.now(UTC)


async def draft_results(db: AsyncSession, draft: Draft) -> list[LookupResult]:
    if draft.lookup_id:
        lookup = await db.get(BarcodeLookup, draft.lookup_id)
        return [LookupResult.model_validate(result) for result in lookup.results]
    sku_id, approved, pending = await intake_versions(
        db,
        draft.store_id,
        BarcodeScheme(draft.scheme),
        draft.normalized_barcode,
    )
    candidate = approved if approved and approved.id == draft.candidate_version_id else pending
    if candidate and candidate.id == draft.candidate_version_id:
        try:
            fields = snapshot_fields(await intake_snapshot(db, candidate))
        except (CommandProblem, ValidationError):
            fields = []
        is_approved = approved and candidate.id == approved.id
        return [
            result(
                "internal-catalogue",
                "APPROVED" if is_approved else "PENDING",
                "MATCH",
                sku_id=sku_id,
                version_id=candidate.id,
                fields=fields,
                trusted=bool(is_approved),
            )
        ]
    return []


async def compare(db: AsyncSession, draft_id: UUID) -> Comparison:
    observations = list(
        await db.scalars(
            select(Observation)
            .where(Observation.draft_id == draft_id)
            .order_by(Observation.revision, Observation.id)
        )
    )
    confirmations = await db.scalars(
        select(Confirmation)
        .where(Confirmation.draft_id == draft_id)
        .order_by(Confirmation.revision)
    )
    latest = {confirmed.field: confirmed for confirmed in confirmations}
    grouped: dict[str, list[Observation]] = defaultdict(list)
    for observation in observations:
        grouped[observation.field].append(observation)
    selected = {}
    conflicts = {}
    for field, candidates in grouped.items():
        confirmed = latest.get(field)
        active = next(
            (item for item in candidates if confirmed and item.id == confirmed.observation_id), None
        )
        if active is not None and not any(
            item.revision > confirmed.revision
            and _canonical(item.value) != _canonical(active.value)
            for item in candidates
        ):
            selected[field] = (active, confirmed)
        elif len({_canonical(item.value) for item in candidates}) > 1:
            conflicts[field] = candidates
    return Comparison(observations, selected, conflicts)


async def update_trust(db: AsyncSession, draft: Draft) -> Comparison:
    current = await compare(db, draft.id)
    results = await draft_results(db, draft)
    results = [
        item
        for item in results
        if item.supplier_id is None or item.supplier_id == draft.supplier_id
    ]
    if any(item.source == "APPROVED" for item in results):
        _, approved, _ = await intake_versions(
            db,
            draft.store_id,
            BarcodeScheme(draft.scheme),
            draft.normalized_barcode,
        )
        results = [
            item.model_copy(update={"source": "PENDING", "trusted": False})
            if item.source == "APPROVED" and (approved is None or approved.id != item.version_id)
            else item
            for item in results
        ]
    values = {key: item.value for key, (item, _) in current.selections.items()}
    draft.trust_tier, draft.trust_reasons = trust(results, values, bool(current.conflicts))
    draft.trust_reasons += await supplier_issues(
        db,
        draft.store_id,
        draft.supplier_id,
        draft.purchase_ref,
        draft.scheme,
        draft.normalized_barcode,
    )
    if "PURCHASE_REFERENCE_MISMATCH" in draft.trust_reasons:
        draft.trust_tier = 3
    return current


async def create_draft(
    db: AsyncSession, body: DraftSeed, actor_id: UUID, request_id: UUID
) -> Draft:
    code = barcode_identity(body.scheme, body.barcode)
    fingerprint = sha256(
        _canonical(
            body.model_dump(mode="json")
            | {
                "barcode": code,
                "actor_id": str(actor_id),
            }
        ).encode()
    ).hexdigest()
    await lock_identity(db, "draft", f"{body.store_id}:{body.client_draft_id}")
    existing = await db.scalar(
        select(Draft).where(
            Draft.store_id == body.store_id,
            Draft.client_draft_id == body.client_draft_id,
        )
    )
    if existing is not None:
        if existing.creation_fingerprint != fingerprint:
            raise CommandProblem(409, "CLIENT_DRAFT_CONFLICT")
        return existing
    if body.supplier_id and not await supplier_exists(db, body.supplier_id):
        raise CommandProblem(422, "SUPPLIER_NOT_FOUND")
    lookup = await db.get(BarcodeLookup, body.lookup_id) if body.lookup_id else None
    if body.lookup_id and (
        lookup is None
        or (lookup.store_id, lookup.scheme, lookup.normalized_barcode)
        != (body.store_id, body.scheme, code)
    ):
        raise CommandProblem(404, "BARCODE_LOOKUP_NOT_FOUND")
    sku_id, approved, pending = await intake_versions(db, body.store_id, body.scheme, code)
    candidate = next(
        (row for row in (approved, pending) if row and row.id == body.candidate_version_id), None
    )
    if body.candidate_version_id and candidate is None:
        raise CommandProblem(409, "CATALOGUE_CANDIDATE_CHANGED")
    candidate = candidate or approved or pending
    draft = Draft(
        store_id=body.store_id,
        client_draft_id=body.client_draft_id,
        creation_fingerprint=fingerprint,
        created_by=actor_id,
        scheme=body.scheme,
        normalized_barcode=code,
        lookup_id=body.lookup_id,
        supplier_id=body.supplier_id,
        purchase_ref=body.purchase_ref,
        candidate_sku_id=sku_id,
        candidate_version_id=candidate.id if candidate else None,
        trust_reasons=[],
    )
    db.add(draft)
    await db.flush()
    observations = []
    results = await draft_results(db, draft)
    if candidate:
        internal = next((item for item in results if item.version_id == candidate.id), None)
        if internal is None:
            try:
                fields = snapshot_fields(await intake_snapshot(db, candidate))
            except (CommandProblem, ValidationError):
                fields = []
            observations.extend(
                _observations(
                    draft,
                    fields,
                    "APPROVED" if approved and approved.id == candidate.id else "PENDING",
                    provider="internal-catalogue",
                    provider_reference=str(candidate.id),
                )
            )
    for item in results:
        if item.status == "MATCH":
            observations.extend(
                _observations(
                    draft,
                    item.fields,
                    item.source,
                    provider=item.provider,
                    provider_reference=item.source_reference
                    or (str(item.version_id) if item.version_id else None),
                )
            )
    db.add_all(observations)
    await update_trust(db, draft)
    audit_draft(db, draft, actor_id, request_id, "create")
    return draft


def _observations(
    draft: Draft,
    fields: list[FieldValue],
    source: str,
    *,
    provider: str | None = None,
    actor_id: UUID | None = None,
    evidence_id: UUID | None = None,
    provider_reference: str | None = None,
    extraction_id: UUID | None = None,
) -> list[Observation]:
    return [
        Observation(
            draft_id=draft.id,
            store_id=draft.store_id,
            field=field.field,
            value=field.value,
            source=source,
            provider=provider,
            provider_reference=provider_reference,
            extraction_id=extraction_id,
            actor_id=actor_id,
            evidence_id=evidence_id,
            confidence=getattr(field, "confidence", None),
            revision=draft.revision,
        )
        for field in fields
    ]


async def capture(
    db: AsyncSession, draft: Draft, body: DraftUpdate, actor_id: UUID, request_id: UUID
) -> None:
    require_capture(draft)
    if body.supplier_id and not await supplier_exists(db, body.supplier_id):
        raise CommandProblem(422, "SUPPLIER_NOT_FOUND")
    if {"supplier_id", "purchase_ref"}.intersection(body.model_fields_set):
        if "supplier_id" in body.model_fields_set:
            draft.supplier_id = body.supplier_id
        if "purchase_ref" in body.model_fields_set:
            draft.purchase_ref = body.purchase_ref
    if len({entry.field for entry in body.fields}) != len(body.fields):
        raise CommandProblem(422, "DUPLICATE_FIELD")
    await _check_observation_capacity(db, draft.id, len(body.fields))
    bump(draft)
    db.add_all(_observations(draft, body.fields, "STAFF", actor_id=actor_id))
    await update_trust(db, draft)
    audit_draft(db, draft, actor_id, request_id, "capture")


async def authorized_draft_evidence(
    db: AsyncSession,
    draft: Draft,
    actor: ActorContext,
    evidence_id: UUID,
    *,
    attached: bool,
):
    evidence = await evidence_for_store(db, draft.store_id, evidence_id)
    if evidence is None or (
        evidence.uploaded_by != actor.user_id
        and not await has_permission(
            db,
            actor,
            PermissionCode.PRODUCT_APPROVE,
            store_id=draft.store_id,
        )
    ):
        raise CommandProblem(404, "EVIDENCE_NOT_FOUND")
    if attached and await db.get(DraftEvidence, (draft.id, evidence_id)) is None:
        raise CommandProblem(404, "EVIDENCE_NOT_ATTACHED")
    return evidence


async def attach(
    db: AsyncSession, draft: Draft, actor: ActorContext, evidence_id: UUID, key: UUID
) -> None:
    require_capture(draft)
    evidence = await authorized_draft_evidence(db, draft, actor, evidence_id, attached=False)
    if await db.get(DraftEvidence, (draft.id, evidence.id)) is None:
        db.add(
            DraftEvidence(
                draft_id=draft.id,
                evidence_id=evidence.id,
                store_id=draft.store_id,
                actor_id=actor.user_id,
            )
        )
        bump(draft)
        audit_draft(db, draft, actor.user_id, key, "attach", evidence_id=str(evidence.id))


async def add_extraction(
    db: AsyncSession,
    draft: Draft,
    fields: list[FieldValue],
    provider: str,
    evidence_id: UUID,
    run_id: UUID,
) -> None:
    await _check_observation_capacity(db, draft.id, len(fields))
    db.add_all(
        _observations(
            draft, fields, "OCR", provider=provider, evidence_id=evidence_id, extraction_id=run_id
        )
    )
    await update_trust(db, draft)


async def _check_observation_capacity(db: AsyncSession, draft_id: UUID, additional: int) -> None:
    count = await db.scalar(
        select(func.count()).select_from(Observation).where(Observation.draft_id == draft_id)
    )
    if count + additional > 800:
        raise CommandProblem(409, "DRAFT_OBSERVATION_LIMIT")


def required_evidence(field: str) -> set[EvidenceCategory]:
    if field in LOT_FIELDS:
        return {
            "batch_no": {EvidenceCategory.BATCH_MANUFACTURE, EvidenceCategory.LOT},
            "manufactured_printed": {EvidenceCategory.BATCH_MANUFACTURE, EvidenceCategory.LOT},
            "expiry_printed": {EvidenceCategory.EXPIRY, EvidenceCategory.LOT},
            "pack_mrp_paise": {EvidenceCategory.PRINTED_MRP, EvidenceCategory.LOT},
        }[field]
    label = {EvidenceCategory.LABEL, EvidenceCategory.BACK}
    if field in DECLARATION_FIELDS:
        label |= {
            "allergens": {EvidenceCategory.ALLERGEN},
            "may_contain": {EvidenceCategory.ALLERGEN},
            "ingredients": {EvidenceCategory.INGREDIENTS},
            "nutrition": {EvidenceCategory.NUTRITION},
            "nutrition_basis": {EvidenceCategory.NUTRITION},
            "fssai": {EvidenceCategory.REGULATORY},
        }.get(field, {EvidenceCategory.REGULATORY})
    else:
        label.add(EvidenceCategory.FRONT)
        if field == "mrp_paise":
            label.add(EvidenceCategory.PRINTED_MRP)
    return label


async def confirm(
    db: AsyncSession,
    draft: Draft,
    actor: ActorContext,
    observation_id: UUID,
    evidence_id: UUID,
    reason: str,
    key: UUID,
    *,
    resolve: bool,
) -> None:
    require_capture(draft)
    observation = await db.get(Observation, observation_id)
    if observation is None or observation.draft_id != draft.id:
        raise CommandProblem(404, "OBSERVATION_NOT_FOUND")
    evidence = await authorized_draft_evidence(db, draft, actor, evidence_id, attached=True)
    if evidence.category not in required_evidence(observation.field):
        raise CommandProblem(422, "FIELD_EVIDENCE_MISMATCH", observation.field)
    comparison = await compare(db, draft.id)
    if (observation.field in comparison.conflicts) != resolve:
        raise CommandProblem(
            409,
            "FIELD_CONFLICT_REQUIRES_RESOLUTION" if not resolve else "FIELD_HAS_NO_OPEN_CONFLICT",
        )
    selected = comparison.selections.get(observation.field)
    if selected is not None and _canonical(selected[0].value) != _canonical(observation.value):
        raise CommandProblem(409, "NEW_FIELD_OBSERVATION_REQUIRED")
    bump(draft)
    db.add(
        Confirmation(
            draft_id=draft.id,
            field=observation.field,
            observation_id=observation.id,
            evidence_id=evidence.id,
            actor_id=actor.user_id,
            reason=reason,
            revision=draft.revision,
        )
    )
    await update_trust(db, draft)
    audit_draft(
        db, draft, actor.user_id, key, "resolve" if resolve else "confirm", field=observation.field
    )


async def submit(
    db: AsyncSession,
    draft: Draft,
    actor_id: UUID,
    request_id: UUID,
    *,
    manufacturer_pack: bool = False,
) -> bool:
    if draft.state != "REVIEW":
        raise CommandProblem(409, "DRAFT_STATE_CONFLICT", draft.state)
    comparison = await update_trust(db, draft)
    if comparison.conflicts:
        raise CommandProblem(409, "DRAFT_FIELD_CONFLICT", *sorted(comparison.conflicts))
    confirmed = {field: item.value for field, (item, _) in comparison.selections.items()}
    if not {"name", "is_packaged_food"}.issubset(confirmed):
        raise CommandProblem(
            422,
            "HUMAN_CONFIRMATION_REQUIRED",
            *sorted({"name", "is_packaged_food"} - confirmed.keys()),
        )
    relevant_label = await db.scalar(
        select(DraftEvidence.evidence_id)
        .join(EvidenceObject, EvidenceObject.id == DraftEvidence.evidence_id)
        .where(DraftEvidence.draft_id == draft.id, EvidenceObject.category.in_(("LABEL", "BACK")))
        .limit(1)
    )
    if relevant_label is None:
        raise CommandProblem(422, "LABEL_EVIDENCE_REQUIRED")
    if "PURCHASE_REFERENCE_MISMATCH" in draft.trust_reasons:
        raise CommandProblem(422, "PURCHASE_REFERENCE_MISMATCH")
    await lock_identity(db, "catalogue-barcode", f"{draft.scheme}:{draft.normalized_barcode}")
    sku_id, approved, latest = await intake_versions(
        db,
        draft.store_id,
        BarcodeScheme(draft.scheme),
        draft.normalized_barcode,
    )
    candidate = next(
        (row for row in (approved, latest) if row and row.id == draft.candidate_version_id), None
    )
    candidate = candidate or approved or latest
    if (sku_id, candidate.id if candidate else None) != (
        draft.candidate_sku_id,
        draft.candidate_version_id,
    ):
        raise CommandProblem(409, "CATALOGUE_CANDIDATE_CHANGED")
    if manufacturer_pack and (sku_id is not None or draft.correction_decision_id):
        raise CommandProblem(409, "EXISTING_PRODUCT_TYPE_LOCKED")
    if sku_id is not None:
        await lock_sku(db, sku_id)
    base = await intake_snapshot(db, candidate) if candidate else None
    data = base.model_dump(mode="json", exclude={"label"}) if base else {}
    data.update(
        {
            key: value
            for key, value in confirmed.items()
            if key not in LOT_FIELDS | DECLARATION_FIELDS | {"is_packaged_food"}
        }
    )
    declarations = base.label.model_dump(mode="json")["declarations"] if base and base.label else {}
    declarations.update(
        {key: value for key, value in confirmed.items() if key in DECLARATION_FIELDS}
    )
    if (
        confirmed["is_packaged_food"]
        and "allergens" not in declarations
        and (base is None or not base.label.is_packaged_food)
    ):
        declarations["allergens"] = {"state": "UNCAPTURED"}
    data["label"] = {
        "is_packaged_food": confirmed["is_packaged_food"],
        "declarations": declarations,
    }
    try:
        content = VersionContent.model_validate(data)
    except ValidationError as error:
        raise CommandProblem(422, "INVALID_CONFIRMED_PRODUCT_DATA") from error
    contributors = {
        item.actor_id
        for item in comparison.observations
        if item.actor_id and item.field not in LOT_FIELDS
    }
    contributors |= {
        entry.actor_id
        for field, (_, entry) in comparison.selections.items()
        if field not in LOT_FIELDS
    }
    if draft.correction_decision_id and candidate:
        from app.modules.catalogue.publication_models import ProductDataDecision

        decision = await db.get(ProductDataDecision, draft.correction_decision_id)
        if decision and decision.product_version_id == candidate.id:
            version, created = await overwrite_pending(
                db,
                version=candidate,
                data=content,
                store_id=draft.store_id,
                actor_id=actor_id,
                contributors=contributors,
                request_id=request_id,
            )
        else:
            raise CommandProblem(409, "CORRECTION_TARGET_CHANGED")
    else:
        version, created = await materialize(
            db,
            store_id=draft.store_id,
            actor_id=actor_id,
            contributors=contributors,
            scheme=BarcodeScheme(draft.scheme),
            code=draft.normalized_barcode,
            sku_id=sku_id,
            base=candidate,
            manufacturer_pack=manufacturer_pack,
            data=content,
        )
    bump(draft)
    draft.state = "SUBMITTED"
    draft.submitted_version_id = version.id
    draft.submitted_sku_id = version.sku_id
    draft.submitted_at = datetime.now(UTC)
    audit_draft(
        db,
        draft,
        actor_id,
        request_id,
        "submit",
        version_id=str(version.id),
        new_version=created,
        trust_tier=str(draft.trust_tier),
    )
    return created

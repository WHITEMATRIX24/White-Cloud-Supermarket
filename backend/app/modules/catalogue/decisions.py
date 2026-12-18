from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.decision_history import current_decisions
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.authenticity.service import lot_decision, product_decision, record_verification
from app.modules.catalogue.models import Product, ProductVersion, Sku
from app.modules.catalogue.publication_models import ProductDataDecision
from app.modules.catalogue.receiving import is_active_supplier
from app.modules.catalogue.versions import assess_version, minimum_expiry, version_contributors
from app.modules.ingestion.evidence import EvidenceCategory, make_bundle
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.ingestion.models import Draft, DraftEvidence
from app.modules.inventory.eligibility import (
    has_other_sellable_version,
    lot_details,
    meets_shelf_life,
    move_eligibility,
    version_lot_ids,
)
from app.modules.platform.stores import active_store_timezone


async def approval(
    db: AsyncSession, store_id: UUID, version_id: UUID
) -> ProductDataDecision | None:
    return await db.scalar(
        current_decisions(ProductDataDecision).where(
            ProductDataDecision.store_id == store_id,
            ProductDataDecision.product_version_id == version_id,
        )
    )


def require_revision(expected_id: UUID | None, current_id: UUID | None) -> None:
    if expected_id != current_id:
        raise CommandProblem(409, "REVISION_CONFLICT")


async def catalogue_gate(
    db: AsyncSession, store_id: UUID, version: ProductVersion, *, lock_policy: bool = False
):
    reasons, policy, label = await assess_version(db, version, lock_policy=lock_policy)
    approved = await approval(db, store_id, version.id)
    if approved is None or approved.outcome != "APPROVED":
        reasons.append("VERSION_UNAPPROVED")
    verified = await product_decision(db, store_id, version.id)
    if verified is None or verified.outcome != "VERIFIED":
        reasons.append("PRODUCT_UNVERIFIED")
    return reasons, policy, label


async def ensure_correction_submitted(db, store_id, version_id):
    if await db.scalar(
        select(Draft.id)
        .where(
            Draft.store_id == store_id,
            Draft.candidate_version_id == version_id,
            Draft.correction_decision_id.is_not(None),
            Draft.state.in_(("CAPTURE", "CORRECTION", "REVIEW")),
        )
        .limit(1)
    ):
        raise CommandProblem(409, "PRODUCT_CORRECTION_IN_PROGRESS")


async def decide_data(
    db: AsyncSession,
    *,
    version: ProductVersion,
    store_id: UUID,
    actor_id: UUID,
    request_id: UUID,
    outcome: str,
    reason: str,
    evidence_ids: list[UUID],
    expected_id: UUID | None,
) -> UUID:
    current = await approval(db, store_id, version.id)
    require_revision(expected_id, current.id if current else None)
    if current and current.outcome in ("APPROVED", "REJECTED"):
        raise CommandProblem(409, "PRODUCT_DATA_DECISION_FINAL")
    required = set()
    if outcome == "APPROVED":
        await ensure_correction_submitted(db, store_id, version.id)
        if actor_id in await version_contributors(db, version):
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        reasons, _, _ = await assess_version(db, version, lock_policy=True)
        if reasons:
            raise CommandProblem(409, "PRODUCT_DATA_INELIGIBLE", *reasons)
        required = {EvidenceCategory.LABEL, EvidenceCategory.PRODUCT_IMAGE}
    bundle = await make_bundle(db, store_id, evidence_ids, required)
    decision = ProductDataDecision(
        product_version_id=version.id,
        store_id=store_id,
        actor_user_id=actor_id,
        request_id=request_id,
        outcome=outcome,
        reason=reason,
        evidence_bundle_id=bundle,
        previous_id=expected_id,
    )
    db.add(decision)
    await db.flush()
    record_event(
        db,
        action="catalogue.product_data",
        outcome="SUCCESS",
        target_type="product_version",
        target_id=version.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={"decision_id": str(decision.id), "decision": outcome, "reason": reason},
    )
    if outcome == "CORRECTION_REQUESTED":
        from app.modules.ingestion.corrections import open_correction

        await open_correction(db, decision)
    return decision.id


async def initial_authenticity_requirements(
    db: AsyncSession, store_id: UUID, version_id: UUID, evidence_ids: list[UUID]
) -> set[EvidenceCategory]:
    """Reuse original receiving photos only when both views belong to one submitted draft."""
    dedicated = await db.scalar(
        select(EvidenceObject.id)
        .where(
            EvidenceObject.id.in_(evidence_ids),
            EvidenceObject.store_id == store_id,
            EvidenceObject.category == EvidenceCategory.PRODUCT,
        )
        .limit(1)
    )
    if dedicated is not None:
        return {EvidenceCategory.PRODUCT}
    rows = await db.execute(
        select(Draft.id, EvidenceObject.category)
        .join(DraftEvidence, DraftEvidence.draft_id == Draft.id)
        .join(EvidenceObject, EvidenceObject.id == DraftEvidence.evidence_id)
        .where(
            Draft.store_id == store_id,
            Draft.state == "SUBMITTED",
            Draft.submitted_version_id == version_id,
            DraftEvidence.store_id == store_id,
            EvidenceObject.store_id == store_id,
            EvidenceObject.id.in_(evidence_ids),
            EvidenceObject.content_type.in_(("image/jpeg", "image/png")),
        )
    )
    by_draft: dict[UUID, set[str]] = {}
    for draft_id, category in rows:
        by_draft.setdefault(draft_id, set()).add(category)
    if any(
        categories.intersection({"FRONT", "PRODUCT_IMAGE"})
        and categories.intersection({"BACK", "LABEL"})
        for categories in by_draft.values()
    ):
        return {EvidenceCategory.LABEL, EvidenceCategory.PRODUCT_IMAGE}
    raise CommandProblem(
        422,
        "INVALID_EVIDENCE",
        "Select front and label photos from the same submitted receiving record, "
        "or add dedicated authenticity evidence.",
    )


async def decide_product(
    db: AsyncSession,
    *,
    version: ProductVersion,
    store_id: UUID,
    actor_id: UUID,
    request_id: UUID,
    outcome: str,
    reason: str,
    evidence_ids: list[UUID],
    risk_reasons: list[str],
    expected_id: UUID | None,
) -> UUID:
    current = await product_decision(db, store_id, version.id)
    require_revision(expected_id, current.id if current else None)
    if outcome == "VERIFIED":
        await ensure_correction_submitted(db, store_id, version.id)
        sku = await db.get(Sku, version.sku_id)
        product = await db.get(Product, sku.product_id)
        if actor_id == product.created_by or actor_id in await version_contributors(db, version):
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        if risk_reasons:
            raise CommandProblem(409, "UNRESOLVED_RISK")
    required: set[EvidenceCategory] = set()
    if outcome == "VERIFIED":
        required = (
            await initial_authenticity_requirements(db, store_id, version.id, evidence_ids)
            if current is None
            else {EvidenceCategory.PRODUCT}
        )
    bundle = await make_bundle(
        db,
        store_id,
        evidence_ids,
        required,
        previous_bundle_id=(
            current.evidence_bundle_id
            if outcome == "VERIFIED" and current and current.outcome in ("HELD", "REJECTED")
            else None
        ),
    )
    decision = await record_verification(
        db,
        product_version_id=version.id,
        store_id=store_id,
        actor_id=actor_id,
        request_id=request_id,
        outcome=outcome,
        reason=reason,
        risk_reasons=risk_reasons,
        bundle_id=bundle,
        previous_id=expected_id,
    )
    if outcome != "VERIFIED":
        for seq, lot_id in enumerate(await version_lot_ids(db, store_id, version.id), 1):
            lot, _, _ = await lot_details(db, store_id, lot_id)
            if lot.status == "LIVE" or lot.reserved or lot.picked_for_orders:
                await move_eligibility(
                    db,
                    lot,
                    destination="HELD",
                    decision_id=decision,
                    request_id=request_id,
                    actor_id=actor_id,
                    reason=reason,
                    sequence=seq,
                )
    record_event(
        db,
        action="authenticity.product",
        outcome="SUCCESS",
        target_type="product_version",
        target_id=version.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={"decision_id": str(decision), "decision": outcome, "reason": reason},
    )
    return decision


async def decide_lot(
    db: AsyncSession,
    *,
    lot_id: UUID,
    version: ProductVersion,
    store_id: UUID,
    actor_id: UUID,
    request_id: UUID,
    outcome: str,
    reason: str,
    evidence_ids: list[UUID],
    risk_reasons: list[str],
    expected_id: UUID | None,
    hold_cause: str = "OTHER",
) -> tuple[UUID, int]:
    lot, receiver_id, supplier_id = await lot_details(db, store_id, lot_id)
    current = await lot_decision(db, lot.id)
    require_revision(expected_id, current.id if current else None)
    if lot.status in ("REJECTED", "EXPIRED"):
        raise CommandProblem(409, "LOT_DECISION_FINAL")
    if outcome in ("VERIFIED", "RELEASED") and risk_reasons:
        raise CommandProblem(409, "UNRESOLVED_RISK")
    if outcome == "VERIFIED":
        await ensure_correction_submitted(db, store_id, version.id)
        if receiver_id == actor_id:
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        if lot.status == "LIVE":
            raise CommandProblem(409, "LOT_ALREADY_LIVE")
    if lot.assembly_id is not None and outcome in ("VERIFIED", "RELEASED"):
        from app.modules.inventory.assembly import validate_output

        await validate_output(db, lot, actor_id)
    if outcome == "RELEASED":
        if current is None or current.outcome != "VERIFIED":
            raise CommandProblem(409, "LOT_UNVERIFIED")
        issues, policy, label = await catalogue_gate(db, store_id, version, lock_policy=True)
        if lot.label_version_id != version.label_version_id or lot.sku_id != version.sku_id:
            issues.append("LOT_LABEL_MISMATCH")
        if lot.pack_mrp_paise != version.mrp_paise:
            issues.append("LOT_MRP_MISMATCH")
        if await has_other_sellable_version(db, store_id, version.sku_id, version.id):
            issues.append("PREVIOUS_VERSION_STILL_SELLABLE")
        if lot.assembly_id is None and not await is_active_supplier(db, supplier_id):
            issues.append("SUPPLIER_INACTIVE")
        timezone = await active_store_timezone(db, store_id)
        if (
            policy
            and label
            and timezone
            and not meets_shelf_life(
                lot.expires_on,
                minimum_expiry(datetime.now(UTC), timezone, policy),
                policy.expiry_required or label.is_packaged_food,
            )
        ):
            issues.append("LOT_SHELF_LIFE")
        if issues:
            raise CommandProblem(409, "LOT_INELIGIBLE", *issues)
    bundle = await make_bundle(
        db,
        store_id,
        evidence_ids,
        {EvidenceCategory.LOT} if outcome in ("VERIFIED", "RELEASED") else set(),
        previous_bundle_id=(
            current.evidence_bundle_id
            if outcome == "VERIFIED" and current and lot.status == "HELD"
            else None
        ),
    )
    decision = await record_verification(
        db,
        lot_id=lot.id,
        product_version_id=version.id,
        store_id=store_id,
        actor_id=actor_id,
        request_id=request_id,
        outcome=outcome,
        reason=reason,
        risk_reasons=risk_reasons,
        bundle_id=bundle,
        previous_id=expected_id,
    )
    moved = 0
    if outcome != "VERIFIED":
        moved = await move_eligibility(
            db,
            lot,
            destination="LIVE" if outcome == "RELEASED" else outcome,
            decision_id=decision,
            request_id=request_id,
            actor_id=actor_id,
            reason=reason,
            hold_cause=hold_cause,
        )
    record_event(
        db,
        action="authenticity.lot",
        outcome="SUCCESS",
        target_type="lot",
        target_id=lot.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={"decision_id": str(decision), "decision": outcome, "reason": reason},
    )
    return decision, moved

from datetime import UTC, datetime
from uuid import UUID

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
    return decision.id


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
        sku = await db.get(Sku, version.sku_id)
        product = await db.get(Product, sku.product_id)
        if actor_id == product.created_by or actor_id in await version_contributors(db, version):
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        if risk_reasons:
            raise CommandProblem(409, "UNRESOLVED_RISK")
    bundle = await make_bundle(
        db,
        store_id,
        evidence_ids,
        {EvidenceCategory.PRODUCT} if outcome == "VERIFIED" else set(),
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
        if receiver_id == actor_id:
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        if lot.status == "LIVE":
            raise CommandProblem(409, "LOT_ALREADY_LIVE")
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
        if not await is_active_supplier(db, supplier_id):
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

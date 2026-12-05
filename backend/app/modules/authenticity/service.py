from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.decision_history import current_decisions
from app.modules.authenticity.models import LotAuthenticityDecision, ProductAuthenticityDecision


async def product_decision(
    db: AsyncSession, store_id: UUID, version_id: UUID
) -> ProductAuthenticityDecision | None:
    return await db.scalar(
        current_decisions(ProductAuthenticityDecision).where(
            ProductAuthenticityDecision.store_id == store_id,
            ProductAuthenticityDecision.product_version_id == version_id,
        )
    )


async def lot_decision(db: AsyncSession, lot_id: UUID) -> LotAuthenticityDecision | None:
    return await db.scalar(
        current_decisions(LotAuthenticityDecision).where(LotAuthenticityDecision.lot_id == lot_id)
    )


async def released_lot_ids(db: AsyncSession, lot_ids: list[UUID]) -> set[UUID]:
    decisions = await db.scalars(
        current_decisions(LotAuthenticityDecision).where(
            LotAuthenticityDecision.lot_id.in_(lot_ids),
            LotAuthenticityDecision.outcome == "RELEASED",
        )
    )
    return {decision.lot_id for decision in decisions}


async def record_verification(
    db: AsyncSession,
    *,
    product_version_id: UUID,
    store_id: UUID,
    outcome: str,
    reason: str,
    risk_reasons: list[str],
    bundle_id: UUID,
    previous_id: UUID | None,
    actor_id: UUID,
    request_id: UUID,
    lot_id: UUID | None = None,
) -> UUID:
    fields = dict(
        product_version_id=product_version_id,
        store_id=store_id,
        outcome=outcome,
        reason=reason,
        risk_reasons=risk_reasons,
        evidence_bundle_id=bundle_id,
        previous_id=previous_id,
        actor_user_id=actor_id,
        request_id=request_id,
    )
    decision = (
        ProductAuthenticityDecision(**fields)
        if lot_id is None
        else LotAuthenticityDecision(lot_id=lot_id, **fields)
    )
    db.add(decision)
    await db.flush()
    return decision.id

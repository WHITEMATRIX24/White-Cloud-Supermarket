from datetime import datetime
from uuid import UUID

from pydantic import Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.effective import EffectiveConfig, next_revision
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.taxation.models import DeliveryTaxProfile, TaxClassification


class TaxProfileInput(EffectiveConfig):
    classification_id: UUID
    rate_basis_points: int = Field(strict=True, ge=0, le=10_000)
    tax_inclusive: bool = Field(strict=True)


async def create_profile(
    db: AsyncSession,
    actor_id: UUID,
    key: UUID,
    body: TaxProfileInput,
) -> DeliveryTaxProfile:
    classification = await db.get(TaxClassification, body.classification_id, with_for_update=True)
    if classification is None:
        raise CommandProblem(422, "TAX_CLASSIFICATION_NOT_FOUND")
    scoped = DeliveryTaxProfile.classification_id == classification.id
    latest = await db.scalar(select(func.max(DeliveryTaxProfile.revision)).where(scoped))
    revision = next_revision(body.expected_revision, latest)
    overlap = await db.scalar(
        select(DeliveryTaxProfile.id)
        .where(
            scoped,
            DeliveryTaxProfile.starts_at < body.ends_at,
            DeliveryTaxProfile.ends_at > body.starts_at,
        )
        .limit(1)
    )
    if overlap:
        raise CommandProblem(409, "TAX_PROFILE_PERIOD_OVERLAP")
    profile = DeliveryTaxProfile(
        **body.model_dump(exclude={"expected_revision"}),
        revision=revision,
        actor_id=actor_id,
    )
    db.add(profile)
    await db.flush()
    record_event(
        db,
        action="taxation.delivery_profile.create",
        outcome="SUCCESS",
        target_type="delivery_tax_profile",
        target_id=profile.id,
        actor_user_id=actor_id,
        request_id=key,
        facts={"revision": str(revision)},
    )
    return profile


async def profile_covering(
    db: AsyncSession,
    profile_id: UUID,
    starts_at: datetime,
    ends_at: datetime,
) -> DeliveryTaxProfile | None:
    return await db.scalar(
        select(DeliveryTaxProfile).where(
            DeliveryTaxProfile.id == profile_id,
            DeliveryTaxProfile.starts_at <= starts_at,
            DeliveryTaxProfile.ends_at >= ends_at,
            DeliveryTaxProfile.ends_at > starts_at,
        )
    )


async def list_profiles(
    db: AsyncSession, after: UUID | None, limit: int
) -> list[DeliveryTaxProfile]:
    stmt = select(DeliveryTaxProfile)
    if after:
        stmt = stmt.where(DeliveryTaxProfile.id > after)
    return list(await db.scalars(stmt.order_by(DeliveryTaxProfile.id).limit(limit)))

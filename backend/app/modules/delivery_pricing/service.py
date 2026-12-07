from dataclasses import dataclass
from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.effective import EffectiveConfig, next_revision
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_pricing.models import DeliveryFeeRule
from app.modules.platform.serviceability import has_active_mapping
from app.modules.platform.stores import lock_operating_store
from app.modules.taxation.delivery import profile_covering


async def areas_with_valid_fees(db: AsyncSession, store: UUID, now: datetime) -> set[UUID]:
    return set(
        await db.scalars(
            select(DeliveryFeeRule.service_area_id)
            .where(
                DeliveryFeeRule.store_id == store,
                DeliveryFeeRule.status == "ACTIVE",
                DeliveryFeeRule.ends_at > now,
            )
            .distinct()
        )
    )


class FeeInput(EffectiveConfig):
    service_area_id: UUID
    tax_profile_id: UUID
    fee_paise: int = Field(strict=True, ge=0, le=10**12)
    currency: Literal["INR"] = "INR"
    status: Literal["ACTIVE", "DISABLED"] = "ACTIVE"


@dataclass(frozen=True)
class DeliveryFee:
    rule_id: UUID
    revision: int
    fee_paise: int
    currency: Literal["INR"]
    tax_profile_id: UUID
    tax_classification_id: UUID
    tax_rate_basis_points: int
    tax_inclusive: bool


async def create_rule(
    db: AsyncSession,
    store_id: UUID,
    actor_id: UUID,
    key: UUID,
    body: FeeInput,
) -> DeliveryFeeRule:
    await lock_operating_store(db, store_id)
    if not await has_active_mapping(db, store_id, body.service_area_id):
        raise CommandProblem(422, "STORE_SERVICE_AREA_INVALID")
    if not await profile_covering(db, body.tax_profile_id, body.starts_at, body.ends_at):
        raise CommandProblem(422, "DELIVERY_TAX_PROFILE_MISSING")
    scope = (
        DeliveryFeeRule.store_id == store_id,
        DeliveryFeeRule.service_area_id == body.service_area_id,
    )
    latest = await db.scalar(select(func.max(DeliveryFeeRule.revision)).where(*scope))
    revision = next_revision(body.expected_revision, latest)
    overlap = await db.scalar(
        select(DeliveryFeeRule.id)
        .where(
            *scope,
            DeliveryFeeRule.starts_at < body.ends_at,
            DeliveryFeeRule.ends_at > body.starts_at,
        )
        .limit(1)
    )
    if overlap:
        raise CommandProblem(409, "DELIVERY_FEE_PERIOD_OVERLAP")
    rule = DeliveryFeeRule(
        store_id=store_id,
        actor_id=actor_id,
        revision=revision,
        **body.model_dump(exclude={"expected_revision"}),
    )
    db.add(rule)
    await db.flush()
    record_event(
        db,
        action="delivery_pricing.rule.create",
        outcome="SUCCESS",
        target_type="delivery_fee_rule",
        target_id=rule.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"revision": str(revision)},
    )
    return rule


async def resolve_fee(
    db: AsyncSession,
    store_id: UUID,
    area_id: UUID,
    at: datetime,
) -> tuple[DeliveryFee | None, str | None]:
    rule = await db.scalar(
        select(DeliveryFeeRule).where(
            DeliveryFeeRule.store_id == store_id,
            DeliveryFeeRule.service_area_id == area_id,
            DeliveryFeeRule.status == "ACTIVE",
            DeliveryFeeRule.starts_at <= at,
            DeliveryFeeRule.ends_at > at,
        )
    )
    if rule is None or not await has_active_mapping(db, store_id, area_id):
        return None, "DELIVERY_FEE_UNCONFIGURED"
    profile = await profile_covering(db, rule.tax_profile_id, at, at)
    if profile is None:
        return None, "DELIVERY_TAX_PROFILE_MISSING"
    return DeliveryFee(
        rule.id,
        rule.revision,
        rule.fee_paise,
        "INR",
        profile.id,
        profile.classification_id,
        profile.rate_basis_points,
        profile.tax_inclusive,
    ), None


async def list_rules(
    db: AsyncSession,
    store_id: UUID,
    area_id: UUID | None,
    after: UUID | None,
    limit: int,
) -> list[DeliveryFeeRule]:
    query = select(DeliveryFeeRule).where(DeliveryFeeRule.store_id == store_id)
    if area_id:
        query = query.where(DeliveryFeeRule.service_area_id == area_id)
    if after:
        query = query.where(DeliveryFeeRule.id > after)
    return list(await db.scalars(query.order_by(DeliveryFeeRule.id).limit(limit)))

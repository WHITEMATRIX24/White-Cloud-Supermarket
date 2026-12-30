from datetime import datetime
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, field_validator, model_validator
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.effective import EffectiveConfig, next_revision
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_pricing.service import DeliveryFee
from app.modules.platform.serviceability import POSTAL_CODE_PATTERN
from app.modules.platform.stores import lock_operating_store
from app.modules.taxation.commerce_models import ProductTaxProfile, StoreTaxContext
from app.modules.taxation.models import TaxClassification

BASIS = 10_000
Bps = Annotated[int, Field(strict=True, ge=0, le=BASIS)]
Reference = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
StateName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
PostalCode = Annotated[str, StringConstraints(pattern=POSTAL_CODE_PATTERN)]


class ProductTaxInput(EffectiveConfig):
    classification_id: UUID
    hsn: Annotated[str, StringConstraints(pattern=r"^[0-9]{4,8}$")]
    cgst_bps: Bps
    sgst_bps: Bps
    igst_bps: Bps
    cess_bps: Bps = 0
    tax_inclusive: bool = Field(strict=True)
    review_reference: Reference

    @model_validator(mode="after")
    def valid_components(self):
        if self.cgst_bps + self.sgst_bps > BASIS:
            raise ValueError("Combined intra-state rate exceeds 100 percent")
        return self


class StoreTaxInput(EffectiveConfig):
    origin_state: StateName
    approved_postal_states: dict[PostalCode, StateName] = Field(min_length=1, max_length=20_000)
    seller_registration_ref: Reference
    delivery_central_share_bps: Bps
    review_reference: Reference

    @field_validator("approved_postal_states")
    @classmethod
    def normalized_states(cls, states: dict[str, str]) -> dict[str, str]:
        return {postal: normalize_state(state) for postal, state in states.items()}


def normalize_state(state: str) -> str:
    return " ".join(state.casefold().split())


class TaxAmounts(BaseModel):
    profile_id: UUID
    profile_revision: int
    classification_id: UUID
    hsn: str | None = None
    tax_inclusive: bool
    taxable_paise: int
    tax_paise: int
    added_paise: int
    gross_paise: int
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    rate_basis_points: int
    central_allocation_numerator: int
    central_allocation_denominator: int
    cess_basis_points: int = 0
    cess_paise: int = 0


class TaxSupply(BaseModel):
    context_id: UUID
    context_revision: int
    seller_registration_ref: str
    origin_state: str
    destination_state: str
    interstate: bool
    delivery_central_share_bps: int


def _nearest(numerator: int, denominator: int) -> int:
    return (2 * numerator + denominator) // (2 * denominator)


def compute_tax(
    sticker_paise: int,
    *,
    rate_bps: int,
    inclusive: bool,
    interstate: bool,
    central_numerator: int,
    central_denominator: int,
    profile_id: UUID,
    profile_revision: int,
    classification_id: UUID,
    hsn: str | None = None,
    cess_bps: int = 0,
) -> TaxAmounts:
    combined = rate_bps + cess_bps
    divisor = BASIS + combined if inclusive else BASIS
    tax = _nearest(sticker_paise * combined, divisor)
    cess = _nearest(tax * cess_bps, combined) if cess_bps else 0
    gst = tax - cess
    central = 0 if interstate else _nearest(gst * central_numerator, central_denominator)
    added = 0 if inclusive else tax
    return TaxAmounts(
        profile_id=profile_id,
        profile_revision=profile_revision,
        classification_id=classification_id,
        hsn=hsn,
        tax_inclusive=inclusive,
        taxable_paise=sticker_paise - tax if inclusive else sticker_paise,
        tax_paise=tax,
        added_paise=added,
        gross_paise=sticker_paise + added,
        cgst_paise=central,
        sgst_paise=0 if interstate else gst - central,
        igst_paise=gst if interstate else 0,
        rate_basis_points=rate_bps,
        central_allocation_numerator=central_numerator,
        central_allocation_denominator=central_denominator,
        cess_basis_points=cess_bps,
        cess_paise=cess,
    )


async def resolve_supply(
    db: AsyncSession,
    store_id: UUID,
    postal_code: str,
    destination: str,
    at: datetime,
) -> TaxSupply:
    state = normalize_state(destination)
    context = await db.scalar(
        select(StoreTaxContext).where(
            StoreTaxContext.store_id == store_id,
            StoreTaxContext.starts_at <= at,
            StoreTaxContext.ends_at > at,
        )
    )
    if context is None or context.approved_postal_states.get(postal_code) != state:
        raise CommandProblem(409, "TAX_CONFIGURATION_REQUIRED", "PLACE_OF_SUPPLY")
    return TaxSupply(
        context_id=context.id,
        context_revision=context.revision,
        seller_registration_ref=context.seller_registration_ref,
        origin_state=context.origin_state,
        destination_state=state,
        interstate=state != context.origin_state,
        delivery_central_share_bps=context.delivery_central_share_bps,
    )


async def inclusive_review_reference(
    db: AsyncSession, classification: UUID, at: datetime
) -> str | None:
    """Use only the active reviewed profile for a matching classification."""
    return await db.scalar(
        select(ProductTaxProfile.review_reference).where(
            ProductTaxProfile.classification_id == classification,
            ProductTaxProfile.starts_at <= at,
            ProductTaxProfile.ends_at > at,
            ProductTaxProfile.tax_inclusive.is_(True),
        )
    )


async def product_tax(
    db: AsyncSession,
    classification: UUID,
    sticker_paise: int,
    supply: TaxSupply,
    at: datetime,
) -> TaxAmounts:
    profile = await db.scalar(
        select(ProductTaxProfile).where(
            ProductTaxProfile.classification_id == classification,
            ProductTaxProfile.starts_at <= at,
            ProductTaxProfile.ends_at > at,
        )
    )
    if profile is None:
        raise CommandProblem(409, "TAX_CONFIGURATION_REQUIRED", "PRODUCT_PROFILE")
    local_rate = profile.cgst_bps + profile.sgst_bps
    return compute_tax(
        sticker_paise,
        rate_bps=profile.igst_bps if supply.interstate else local_rate,
        inclusive=profile.tax_inclusive,
        interstate=supply.interstate,
        central_numerator=profile.cgst_bps,
        central_denominator=local_rate or 1,
        profile_id=profile.id,
        profile_revision=profile.revision,
        classification_id=profile.classification_id,
        hsn=profile.hsn,
        cess_bps=profile.cess_bps,
    )


async def delivery_tax(
    db: AsyncSession, fee: DeliveryFee, supply: TaxSupply, at: datetime
) -> TaxAmounts:
    from app.modules.taxation.delivery import profile_covering

    profile = await profile_covering(db, fee.tax_profile_id, at, at)
    if profile is None:
        raise CommandProblem(409, "TAX_CONFIGURATION_REQUIRED", "DELIVERY_PROFILE")
    return compute_tax(
        fee.fee_paise,
        rate_bps=profile.rate_basis_points,
        inclusive=profile.tax_inclusive,
        interstate=supply.interstate,
        central_numerator=supply.delivery_central_share_bps,
        central_denominator=BASIS,
        profile_id=profile.id,
        profile_revision=profile.revision,
        classification_id=profile.classification_id,
    )


async def _new_version(db: AsyncSession, model, scope, body: EffectiveConfig) -> int:
    latest = await db.scalar(select(func.max(model.revision)).where(scope))
    revision = next_revision(body.expected_revision, latest)
    overlap = await db.scalar(
        select(model.id)
        .where(
            scope,
            model.starts_at < body.ends_at,
            model.ends_at > body.starts_at,
        )
        .limit(1)
    )
    if overlap:
        raise CommandProblem(409, "TAX_PROFILE_PERIOD_OVERLAP")
    return revision


async def create_product_profile(
    db: AsyncSession,
    actor: UUID,
    key: UUID,
    body: ProductTaxInput,
) -> ProductTaxProfile:
    classification = await db.get(TaxClassification, body.classification_id, with_for_update=True)
    if classification is None:
        raise CommandProblem(422, "TAX_CLASSIFICATION_NOT_FOUND")
    revision = await _new_version(
        db, ProductTaxProfile, ProductTaxProfile.classification_id == classification.id, body
    )
    row = ProductTaxProfile(
        **body.model_dump(exclude={"expected_revision", "reason"}),
        revision=revision,
        reviewed_by=actor,
    )
    db.add(row)
    await db.flush()
    record_event(
        db,
        action="taxation.product_profile.create",
        outcome="SUCCESS",
        target_type="product_tax_profile",
        target_id=row.id,
        actor_user_id=actor,
        request_id=key,
        facts={"reason": body.reason},
    )
    return row


async def create_store_context(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    body: StoreTaxInput,
) -> StoreTaxContext:
    await lock_operating_store(db, store_id)
    revision = await _new_version(db, StoreTaxContext, StoreTaxContext.store_id == store_id, body)
    values = body.model_dump(exclude={"expected_revision", "reason", "origin_state"})
    row = StoreTaxContext(
        **values,
        origin_state=normalize_state(body.origin_state),
        store_id=store_id,
        reviewed_by=actor,
        revision=revision,
    )
    db.add(row)
    await db.flush()
    record_event(
        db,
        action="taxation.store_context.create",
        outcome="SUCCESS",
        target_type="store_tax_context",
        target_id=row.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"reason": body.reason},
    )
    return row

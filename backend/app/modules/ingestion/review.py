from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.modules.ingestion.models import Draft


def submitted_versions(store_id: UUID):
    return (
        select(Draft.submitted_version_id.label("product_version_id"))
        .where(
            Draft.store_id == store_id,
            Draft.state == "SUBMITTED",
            Draft.submitted_version_id.is_not(None),
        )
        .distinct()
    )


def withdrawn_only_versions(store_id: UUID):
    """Versions withdrawn at this store with no remaining active submission."""
    return (
        select(Draft.submitted_version_id)
        .where(
            Draft.store_id == store_id,
            Draft.state == "ABANDONED",
            Draft.submitted_version_id.is_not(None),
            Draft.submitted_version_id.not_in(submitted_versions(store_id)),
        )
        .distinct()
    )


async def is_withdrawn_version(db: AsyncSession, store_id: UUID, version_id: UUID) -> bool:
    return (
        await db.scalar(
            withdrawn_only_versions(store_id)
            .where(Draft.submitted_version_id == version_id)
            .limit(1)
        )
        is not None
    )


async def submitted_version_ids(
    db: AsyncSession, store_id: UUID, after: UUID | None, limit: int
) -> list[UUID]:
    query = submitted_versions(store_id)
    if after is not None:
        query = query.where(Draft.submitted_version_id > after)
    return list(await db.scalars(query.order_by(Draft.submitted_version_id).limit(limit)))


async def has_submitted_version(db: AsyncSession, store_id: UUID, version_id: UUID) -> bool:
    return (
        await db.scalar(
            select(Draft.id)
            .where(
                Draft.store_id == store_id,
                Draft.submitted_version_id == version_id,
                Draft.state == "SUBMITTED",
            )
            .limit(1)
        )
        is not None
    )


def superseded_correction_versions(store_id: UUID):
    """Only versions explicitly replaced by a submitted correction at this store."""
    corrected = aliased(Draft)
    return (
        select(Draft.submitted_version_id)
        .join(corrected, corrected.correction_source_id == Draft.id)
        .where(
            Draft.store_id == store_id,
            corrected.store_id == store_id,
            Draft.state == "SUBMITTED",
            corrected.state.in_(("SUBMITTED", "CORRECTION", "REVIEW", "CAPTURE")),
            Draft.submitted_version_id.is_not(None),
            (
                (corrected.submitted_version_id.is_not(None))
                & (corrected.submitted_version_id != Draft.submitted_version_id)
            )
            | (
                (corrected.state.in_(("CORRECTION", "REVIEW", "CAPTURE")))
                & (corrected.candidate_version_id.is_not(None))
                & (corrected.candidate_version_id != Draft.submitted_version_id)
            ),
        )
        .distinct()
    )


def replaced_draft_ids(store_id: UUID):
    """Hide the source once an active or submitted correction replaces its work item."""
    return (
        select(Draft.correction_source_id)
        .where(
            Draft.store_id == store_id,
            Draft.correction_source_id.is_not(None),
            Draft.state.in_(("CAPTURE", "REVIEW", "CORRECTION", "SUBMITTED")),
        )
        .distinct()
    )


async def correction_in_progress(db, store_id: UUID, version_id: UUID) -> bool:
    return bool(
        await db.scalar(
            select(Draft.id)
            .where(
                Draft.store_id == store_id,
                Draft.candidate_version_id == version_id,
                Draft.correction_decision_id.is_not(None),
                Draft.state.in_(("CAPTURE", "REVIEW", "CORRECTION")),
            )
            .limit(1)
        )
    )

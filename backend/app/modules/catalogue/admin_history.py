from datetime import datetime
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.modules.audit.models import AuditEvent
from app.modules.authenticity.models import LotAuthenticityDecision, ProductAuthenticityDecision
from app.modules.catalogue.publication_models import (
    ProductDataDecision,
    StoreListing,
    StorePriceSupersession,
    StorePriceVersion,
)
from app.modules.catalogue.router import READ_ERRORS, Actor, Db, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.ingestion.evidence import bundle_evidence_ids
from app.modules.orders.router import Limit, _staff

HistoryKind = Literal[
    "data",
    "product-authenticity",
    "lot-authenticity",
    "publication",
    "prices",
    "versions",
    "inventory",
]
router = APIRouter(route_class=WorkflowRoute, dependencies=[Depends(private_address_response)])


class HistoryEntry(BaseModel):
    id: UUID
    store_id: UUID
    action: str
    occurred_at: datetime
    actor_user_id: UUID | None
    request_id: UUID | None = None
    reason: str | None = None
    outcome: str | None = None
    product_version_id: UUID | None = None
    previous_id: UUID | None = None
    resource_id: UUID | None = None
    evidence_ids: list[UUID] = Field(default_factory=list)
    risk_reasons: list[str] = Field(default_factory=list)
    price_paise: int | None = None
    starts_at: datetime | None = None
    ends_at: datetime | None = None


class HistoryPage(BaseModel):
    items: list[HistoryEntry]
    next_after: UUID | None


DECISIONS = {
    "data": (ProductDataDecision, PermissionCode.PRODUCT_APPROVE),
    "product-authenticity": (ProductAuthenticityDecision, PermissionCode.PRODUCT_VERIFY),
    "lot-authenticity": (LotAuthenticityDecision, PermissionCode.LOT_VERIFY),
}


def _as_uuid(value: object) -> UUID | None:
    try:
        return UUID(value) if isinstance(value, str) else None
    except ValueError:
        return None


@router.get(
    "/manager/stores/{store_id}/history/{kind}",
    tags=["operational decision history"],
    responses=READ_ERRORS,
)
async def operational_history(
    store_id: UUID,
    kind: HistoryKind,
    db: Db,
    actor: Actor,
    limit: Limit = 25,
    after: UUID | None = None,
    version_id: UUID | None = None,
    actor_id: UUID | None = None,
    resource_id: UUID | None = None,
    since: datetime | None = None,
) -> HistoryPage:
    if since and since.tzinfo is None:
        raise CommandProblem(422, "TIMEZONE_REQUIRED")
    if kind in DECISIONS:
        model, permission = DECISIONS[kind]
        await _staff(db, actor, permission, store_id)
        query = select(model).where(model.store_id == store_id)
        if version_id:
            query = query.where(model.product_version_id == version_id)
        if actor_id:
            query = query.where(model.actor_user_id == actor_id)
        if resource_id:
            resource = model.lot_id if kind == "lot-authenticity" else model.product_version_id
            query = query.where(resource == resource_id)
        if since:
            query = query.where(model.decided_at >= since)
        if after:
            query = query.where(model.id > after)
        records = list(await db.scalars(query.order_by(model.id).limit(limit + 1)))
        entries = [
            HistoryEntry(
                id=row.id,
                store_id=store_id,
                action=kind,
                occurred_at=row.decided_at,
                actor_user_id=row.actor_user_id,
                request_id=row.request_id,
                reason=row.reason,
                outcome=row.outcome,
                product_version_id=row.product_version_id,
                previous_id=row.previous_id,
                resource_id=getattr(row, "lot_id", row.product_version_id),
                evidence_ids=await bundle_evidence_ids(db, row.evidence_bundle_id),
                risk_reasons=getattr(row, "risk_reasons", []),
            )
            for row in records[:limit]
        ]
    elif kind == "prices":
        await _staff(db, actor, PermissionCode.STORE_PRICE, store_id)
        query = (
            select(StorePriceVersion)
            .join(StoreListing, StoreListing.id == StorePriceVersion.listing_id)
            .where(StoreListing.store_id == store_id)
        )
        if version_id:
            query = query.where(StorePriceVersion.product_version_id == version_id)
        if actor_id:
            query = query.where(StorePriceVersion.actor_user_id == actor_id)
        if resource_id:
            query = query.where(StorePriceVersion.listing_id == resource_id)
        if since:
            query = query.where(StorePriceVersion.created_at >= since)
        if after:
            query = query.where(StorePriceVersion.id > after)
        records = list(await db.scalars(query.order_by(StorePriceVersion.id).limit(limit + 1)))
        supersessions = {
            entry.price_id: entry.effective_at
            for entry in await db.scalars(
                select(StorePriceSupersession).where(
                    StorePriceSupersession.price_id.in_([r.id for r in records])
                )
            )
        }
        entries = [
            HistoryEntry(
                id=row.id,
                store_id=store_id,
                action=kind,
                occurred_at=row.created_at,
                actor_user_id=row.actor_user_id,
                reason=row.reason,
                product_version_id=row.product_version_id,
                resource_id=row.listing_id,
                price_paise=row.price_paise,
                starts_at=row.starts_at,
                ends_at=supersessions.get(row.id, row.ends_at),
            )
            for row in records[:limit]
        ]
    else:
        permission = {
            "inventory": PermissionCode.RECEIPT_REVIEW,
            "publication": PermissionCode.STORE_PUBLISH,
            "versions": PermissionCode.PRODUCT_APPROVE,
        }[kind]
        await _staff(db, actor, permission, store_id)
        actions = {
            "publication": AuditEvent.action.in_(
                ("catalogue.listing.enable", "catalogue.listing.disable")
            ),
            "versions": AuditEvent.action == "catalogue.version.revise",
            "inventory": AuditEvent.action.startswith("inventory."),
        }
        query = select(AuditEvent).where(AuditEvent.store_id == store_id, actions[kind])
        if version_id:
            if kind == "versions":
                query = query.where(AuditEvent.target_id == version_id)
            else:
                query = query.where(AuditEvent.facts["version_id"].astext == str(version_id))
        if actor_id:
            query = query.where(AuditEvent.actor_user_id == actor_id)
        if resource_id:
            query = query.where(AuditEvent.target_id == resource_id)
        if since:
            query = query.where(AuditEvent.occurred_at >= since)
        if after:
            query = query.where(AuditEvent.id > after)
        records = list(await db.scalars(query.order_by(AuditEvent.id).limit(limit + 1)))
        entries = [
            HistoryEntry(
                id=row.id,
                store_id=store_id,
                action=row.action,
                occurred_at=row.occurred_at,
                actor_user_id=row.actor_user_id,
                request_id=row.request_id,
                reason=row.facts.get("reason"),
                outcome=row.outcome,
                product_version_id=row.target_id
                if kind == "versions"
                else _as_uuid(row.facts.get("version_id")),
                previous_id=_as_uuid(
                    row.facts.get("previous_version_id") or row.facts.get("predecessor_id")
                ),
                resource_id=row.target_id,
            )
            for row in records[:limit]
        ]
    return HistoryPage(
        items=entries, next_after=records[limit - 1].id if len(records) > limit else None
    )

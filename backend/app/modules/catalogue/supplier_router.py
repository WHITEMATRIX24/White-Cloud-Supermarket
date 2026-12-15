import re
from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID, uuid4

from fastapi import APIRouter, Query
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy import func, or_, select, text

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.commands import authorize
from app.modules.catalogue.models import Supplier
from app.modules.catalogue.router import Actor, Db, RequestId, WorkflowRoute
from app.modules.catalogue.supplier_models import SupplierRequest
from app.modules.identity.authorization import PermissionCode
from app.modules.identity.staff_models import StaffProfile
from app.modules.ingestion.evidence import evidence_for_store

router = APIRouter(route_class=WorkflowRoute, tags=["supplier onboarding"])
staff = "/staff/stores/{store_id}/receiving/supplier-requests"
manager = "/manager/stores/{store_id}/supplier-requests"
Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=200)]


class SupplierSubmission(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Text
    phone: Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[+0-9 ()-]{7,40}$")]
    gstin: (
        Annotated[
            str,
            StringConstraints(
                strip_whitespace=True,
                to_upper=True,
                pattern=r"^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$",
            ),
        ]
        | None
    ) = None
    address: Annotated[str, StringConstraints(strip_whitespace=True, min_length=5, max_length=500)]
    invoice_evidence_id: UUID


class SupplierDecision(BaseModel):
    model_config = ConfigDict(extra="forbid")
    outcome: Literal["APPROVED", "REJECTED"]
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=500)]


class SupplierRequestView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    name: str
    phone: str
    gstin: str | None
    address: str
    invoice_evidence_id: UUID
    status: Literal["PENDING", "APPROVED", "REJECTED"]
    supplier_id: UUID | None
    requested_by: UUID
    requester_name: str | None = None
    decided_by: UUID | None
    decision_reason: str | None
    decided_at: datetime | None
    created_at: datetime


class SupplierQueue(BaseModel):
    items: list[SupplierRequestView]
    pending: int
    approved: int
    rejected: int
    next_after: UUID | None = None


def normalize(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower())


async def view(db, row):
    result = SupplierRequestView.model_validate(row)
    result.requester_name = await db.scalar(
        select(StaffProfile.display_name).where(StaffProfile.user_id == row.requested_by)
    )
    return result


async def duplicate(db, name, gstin, *, store_id=None, exclude=None):
    # Suppliers are global in the existing catalogue; serialize identity creation.
    await db.execute(text("SELECT pg_advisory_xact_lock(746219132)"))
    key = normalize(name)
    if not key:
        raise CommandProblem(422, "SUPPLIER_NAME_INVALID")
    existing = await db.scalar(
        select(Supplier.id)
        .where(func.regexp_replace(func.lower(Supplier.name), "[^a-z0-9]", "", "g") == key)
        .limit(1)
    )
    if existing:
        raise CommandProblem(409, "SUPPLIER_ALREADY_REGISTERED")
    match = SupplierRequest.normalized_name == key
    if gstin:
        match = or_(match, SupplierRequest.gstin == gstin)
    query = select(SupplierRequest.id).where(match, SupplierRequest.status == "APPROVED")
    if await db.scalar(query.limit(1)):
        raise CommandProblem(409, "SUPPLIER_ALREADY_REGISTERED")
    if store_id:
        query = select(SupplierRequest.id).where(
            match, SupplierRequest.store_id == store_id, SupplierRequest.status == "PENDING"
        )
        if exclude:
            query = query.where(SupplierRequest.id != exclude)
        if await db.scalar(query.limit(1)):
            raise CommandProblem(409, "SUPPLIER_REQUEST_ALREADY_PENDING")


async def submit(db, store_id, actor_id, key, body):
    evidence = await evidence_for_store(db, store_id, body.invoice_evidence_id)
    if (
        not evidence
        or evidence.category not in {"INVOICE", "PURCHASE"}
        or evidence.uploaded_by != actor_id
    ):
        raise CommandProblem(422, "SUPPLIER_INVOICE_REQUIRED")
    await duplicate(db, body.name, body.gstin, store_id=store_id)
    row = SupplierRequest(
        store_id=store_id,
        requested_by=actor_id,
        normalized_name=normalize(body.name),
        **body.model_dump(),
    )
    db.add(row)
    await db.flush()
    record_event(
        db,
        action="supplier.request",
        outcome="SUCCESS",
        target_type="supplier_request",
        target_id=row.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"status": "PENDING"},
    )
    return await view(db, row)


async def decide(db, store_id, request_id, actor_id, key, body):
    # Lock duplicate identity before request row to keep lock ordering stable.
    await db.execute(text("SELECT pg_advisory_xact_lock(746219132)"))
    row = await db.scalar(
        select(SupplierRequest)
        .where(SupplierRequest.id == request_id, SupplierRequest.store_id == store_id)
        .with_for_update()
    )
    if not row:
        raise CommandProblem(404, "SUPPLIER_REQUEST_NOT_FOUND")
    if row.status != "PENDING":
        raise CommandProblem(409, "SUPPLIER_REQUEST_ALREADY_DECIDED")
    if row.requested_by == actor_id:
        raise CommandProblem(409, "SUPPLIER_REQUIRES_MANAGER_REVIEW")
    if body.outcome == "APPROVED":
        await duplicate(db, row.name, row.gstin)
        supplier = Supplier(code="SUP-" + uuid4().hex[:24].upper(), name=row.name, is_active=True)
        db.add(supplier)
        await db.flush()
        row.supplier_id = supplier.id
    row.status = body.outcome
    row.decided_by = actor_id
    row.decided_at = datetime.now(UTC)
    row.decision_reason = body.reason
    await db.flush()
    record_event(
        db,
        action="supplier." + body.outcome.lower(),
        outcome="SUCCESS",
        target_type="supplier_request",
        target_id=row.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"status": row.status, "reason": body.reason},
    )
    return await view(db, row)


async def queue(db, store_id, requested_by, status, after, limit):
    filters = [SupplierRequest.store_id == store_id]
    if requested_by:
        filters.append(SupplierRequest.requested_by == requested_by)
    counts = dict(
        (
            await db.execute(
                select(SupplierRequest.status, func.count())
                .where(*filters)
                .group_by(SupplierRequest.status)
            )
        ).all()
    )
    query = select(SupplierRequest).where(*filters)
    if status:
        query = query.where(SupplierRequest.status == status)
    if after:
        query = query.where(SupplierRequest.id > after)
    rows = list(await db.scalars(query.order_by(SupplierRequest.id).limit(limit + 1)))
    return SupplierQueue(
        items=[await view(db, r) for r in rows[:limit]],
        pending=counts.get("PENDING", 0),
        approved=counts.get("APPROVED", 0),
        rejected=counts.get("REJECTED", 0),
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.post(staff, status_code=201)
async def request_supplier(
    store_id: UUID, body: SupplierSubmission, actor: Actor, db: Db, key: RequestId
) -> SupplierRequestView:
    await authorize(db, actor, store_id, PermissionCode.RECEIPT_SUBMIT)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"supplier:submit:{store_id}",
        body,
        SupplierRequestView,
        lambda: submit(db, store_id, actor.user_id, key, body),
    )


@router.get(staff)
async def my_supplier_requests(
    store_id: UUID,
    actor: Actor,
    db: Db,
    status: Literal["PENDING", "APPROVED", "REJECTED"] | None = None,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> SupplierQueue:
    await authorize(db, actor, store_id, PermissionCode.RECEIPT_SUBMIT)
    return await queue(db, store_id, actor.user_id, status, after, limit)


@router.get(manager)
async def manager_supplier_requests(
    store_id: UUID,
    actor: Actor,
    db: Db,
    status: Literal["PENDING", "APPROVED", "REJECTED"] | None = None,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> SupplierQueue:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await queue(db, store_id, None, status, after, limit)


@router.post(manager + "/{request_id}/decision")
async def review_supplier(
    store_id: UUID, request_id: UUID, body: SupplierDecision, actor: Actor, db: Db, key: RequestId
) -> SupplierRequestView:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"supplier:decision:{store_id}:{request_id}",
        body,
        SupplierRequestView,
        lambda: decide(db, store_id, request_id, actor.user_id, key, body),
    )

from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.delivery.models import (
    DeliveryAttempt,
    DeliveryTask,
    DispatchBagScan,
    RiderAssignmentEvent,
)
from app.modules.delivery.proof_models import DeliveryProof
from app.modules.fulfilment.models import OrderBag


class AssignmentEntry(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    rider_id: UUID
    actor_id: UUID | None
    action: str
    request_id: UUID
    created_at: datetime


class BagScanEntry(BaseModel):
    bag_id: UUID
    state: str
    scanned_at: datetime


class AttemptEntry(BaseModel):
    id: UUID
    rider_id: UUID
    number: int
    state: str
    created_at: datetime
    dispatched_at: datetime | None
    completed_at: datetime | None
    failure_reason: str | None
    proof_verified_at: datetime | None
    proof_bag_count: int | None
    scans: list[BagScanEntry]


class DeliveryHistory(BaseModel):
    assignments: list[AssignmentEntry]
    attempts: list[AttemptEntry]


async def delivery_history(db: AsyncSession, store: UUID, task_id: UUID) -> DeliveryHistory:
    task = await db.scalar(
        select(DeliveryTask.id).where(DeliveryTask.id == task_id, DeliveryTask.store_id == store)
    )
    if task is None:
        raise CommandProblem(404, "DELIVERY_TASK_NOT_FOUND")

    assignments = await db.scalars(
        select(RiderAssignmentEvent)
        .where(RiderAssignmentEvent.task_id == task)
        .order_by(RiderAssignmentEvent.created_at.desc(), RiderAssignmentEvent.id)
        .limit(100)
    )
    attempts = (
        await db.execute(
            select(DeliveryAttempt, DeliveryProof.verified_at, DeliveryProof.bag_count)
            .outerjoin(DeliveryProof, DeliveryProof.attempt_id == DeliveryAttempt.id)
            .where(DeliveryAttempt.task_id == task)
            .order_by(DeliveryAttempt.number.desc())
            .limit(25)
        )
    ).all()
    scans_by_attempt: dict[UUID, list[BagScanEntry]] = {
        attempt.id: [] for attempt, _, _ in attempts
    }
    if scans_by_attempt:
        scans = await db.execute(
            select(
                DispatchBagScan.attempt_id,
                DispatchBagScan.bag_id,
                OrderBag.state,
                DispatchBagScan.scanned_at,
            )
            .join(OrderBag, OrderBag.id == DispatchBagScan.bag_id)
            .where(DispatchBagScan.attempt_id.in_(scans_by_attempt))
            .order_by(DispatchBagScan.scanned_at, DispatchBagScan.bag_id)
        )
        for attempt_id, bag, state, scanned_at in scans:
            scans_by_attempt[attempt_id].append(
                BagScanEntry(bag_id=bag, state=state, scanned_at=scanned_at)
            )
    return DeliveryHistory(
        assignments=[AssignmentEntry.model_validate(row) for row in assignments],
        attempts=[
            AttemptEntry(
                id=attempt.id,
                rider_id=attempt.rider_id,
                number=attempt.number,
                state=attempt.state,
                created_at=attempt.created_at,
                dispatched_at=attempt.dispatched_at,
                completed_at=attempt.completed_at,
                failure_reason=attempt.failure_reason,
                proof_verified_at=verified_at,
                proof_bag_count=bag_count,
                scans=scans_by_attempt[attempt.id],
            )
            for attempt, verified_at, bag_count in attempts
        ],
    )

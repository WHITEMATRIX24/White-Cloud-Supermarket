from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.inventory.reservation_models import (
    Reservation,
    ReservationAllocation,
    ReservationLine,
)


class OrderStockAllocation(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    allocated: int
    picked: int
    released: int
    remaining: int


class ReservationGeneration(BaseModel):
    id: UUID
    generation: int
    state: str
    expires_at: datetime
    closed_at: datetime | None
    allocations: list[OrderStockAllocation]


async def reservation_generations(
    db: AsyncSession, store_id: UUID, order_id: UUID
) -> list[ReservationGeneration]:
    rows = await db.execute(
        select(Reservation, ReservationAllocation)
        .outerjoin(ReservationLine, ReservationLine.reservation_id == Reservation.id)
        .outerjoin(ReservationAllocation, ReservationAllocation.line_id == ReservationLine.id)
        .where(Reservation.store_id == store_id, Reservation.order_id == order_id)
        .order_by(Reservation.generation, ReservationAllocation.id)
    )
    generations: dict[UUID, ReservationGeneration] = {}
    for reservation, allocation in rows:
        if reservation.id not in generations:
            generations[reservation.id] = ReservationGeneration(
                id=reservation.id,
                generation=reservation.generation,
                state=reservation.state,
                expires_at=reservation.expires_at,
                closed_at=reservation.closed_at,
                allocations=[],
            )
        if allocation:
            generations[reservation.id].allocations.append(
                OrderStockAllocation.model_validate(allocation)
            )
    return list(generations.values())

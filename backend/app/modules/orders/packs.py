"""One customer unit per ordered combo, with its original per-pack contents."""

from uuid import UUID

from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.orders.models import CheckoutQuote, Order, OrderItem


class OrderedPack(BaseModel):
    sku_id: UUID
    name: str
    quantity: int
    contents: list[str]


def pack_summary(snapshot: dict, adjusted: set[UUID] | None = None) -> list[OrderedPack]:
    result = []
    for combo in snapshot.get("combos", []):
        sku = UUID(str(combo["sku_id"]))
        quantity = combo["quantity"]
        if not quantity or (adjusted and sku in adjusted):
            continue
        lines = [
            line for line in snapshot["lines"] if str(line.get("combo_sku_id")) == str(sku)
        ]
        if not lines or any(line["quantity"] % quantity for line in lines):
            continue
        result.append(
            OrderedPack(
                sku_id=sku,
                name=lines[0]["combo_name"],
                quantity=quantity,
                contents=[f"{line['quantity'] // quantity} × {line['name']}" for line in lines],
            )
        )
    return result


async def order_packs(db: AsyncSession, order: Order) -> list[OrderedPack]:
    snapshot = await db.scalar(
        select(CheckoutQuote.snapshot).where(CheckoutQuote.id == order.quote_id)
    )
    if not snapshot or not snapshot.get("combos"):
        return []
    # After a partial cancellation, show the remaining individual lines.
    adjusted = await db.scalars(
        select(OrderItem.combo_sku_id).where(
            OrderItem.order_id == order.id,
            OrderItem.combo_sku_id.is_not(None),
            OrderItem.cancelled_quantity > 0,
        )
    )
    return pack_summary(snapshot, set(adjusted))

from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.fulfilment.models import FulfilmentAdjustment
from app.modules.orders.models import Order, OrderItem
from app.modules.taxation.commerce import TaxAmounts, compute_tax


def cancellation_value(order: Order, item: OrderItem, cancelled_quantity: int) -> int:
    revised = tax_for_quantity(order, item, item.quantity - cancelled_quantity)
    return item.gross_paise - revised.gross_paise


def tax_for_quantity(order: Order, item: OrderItem, quantity: int) -> TaxAmounts:
    tax = TaxAmounts.model_validate(item.tax_snapshot)
    return compute_tax(
        item.unit_price_paise * quantity,
        rate_bps=tax.rate_basis_points,
        inclusive=tax.tax_inclusive,
        interstate=order.delivery_tax_snapshot["supply"]["interstate"],
        central_numerator=tax.central_allocation_numerator,
        central_denominator=tax.central_allocation_denominator,
        profile_id=tax.profile_id,
        profile_revision=tax.profile_revision,
        classification_id=tax.classification_id,
        hsn=tax.hsn,
        cess_bps=tax.cess_basis_points,
    )


async def adjusted_payable(db: AsyncSession, order: Order) -> int:
    reductions = await db.scalar(
        select(func.coalesce(func.sum(FulfilmentAdjustment.amount_paise), 0)).where(
            FulfilmentAdjustment.order_id == order.id
        )
    )
    return order.payable_paise - int(reductions)


def record_reduction(
    db: AsyncSession,
    order: Order,
    actor: UUID,
    key: UUID,
    amount: int,
    reason: str,
    *,
    item: OrderItem | None = None,
    quantity: int = 0,
) -> None:
    db.add(
        FulfilmentAdjustment(
            order_id=order.id,
            order_item_id=item.id if item else None,
            quantity=quantity,
            amount_paise=amount,
            reason=reason,
            request_id=key,
            actor_id=actor,
        )
    )

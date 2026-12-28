"""Local rollback-only mixed tax profile arithmetic and checkout test."""

import asyncio
from uuid import uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.db.session import SessionFactory
from app.modules.catalogue.models import Sku, SkuComboComponent
from app.modules.identity.address_models import CustomerAddress
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import PlaceOrder, place_order
from app.modules.orders.lifecycle import cancel_order
from app.modules.orders.models import Cart


async def main():
    assert settings.app_env == "local"
    async with SessionFactory() as db:
        try:
            parent = await db.scalar(select(Sku).where(Sku.sku_code == "DEMO-COMBO-3"))
            old = await db.scalar(select(Sku).where(Sku.sku_code == "DEMO-20261211-6"))
            milk = await db.scalar(select(Sku).where(Sku.sku_code == "DEMO-20261211-21"))
            part = await db.get(SkuComboComponent, (parent.id, old.id))
            part.component_sku_id = milk.id
            parent.combo_tax_mode = "PER_COMPONENT_INCLUSIVE"
            parent.combo_tax_review_ref = "LOCAL TEST ONLY - synthetic review"
            await db.flush()
            addr = await db.scalar(
                select(CustomerAddress)
                .where(
                    CustomerAddress.archived_at.is_(None),
                    ~CustomerAddress.customer_id.in_(
                        select(Cart.customer_id).where(
                            Cart.status == "ACTIVE", Cart.channel == "APP"
                        )
                    ),
                )
                .limit(1)
            )
            assert addr
            owner = addr.customer_id
            cart = await carts.create_cart(db, owner, carts.CartCreate(address_id=addr.id), uuid4())
            cart = await carts.change_line(
                db,
                owner,
                cart.id,
                parent.id,
                "add",
                carts.SetQuantity(expected_revision=cart.revision, quantity=1),
                uuid4(),
            )
            quote = await quotes.create_quote(
                db,
                owner,
                uuid4(),
                quotes.QuoteRequest(cart_id=cart.id, expected_revision=cart.revision),
            )
            assert quote.merchandise_paise == 19900
            assert sum(line.tax.gross_paise for line in quote.lines) == 19900
            assert {line.tax.rate_basis_points for line in quote.lines} == {0, 500}
            assert any(line.tax.tax_paise > 0 for line in quote.lines)
            order = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(quote_id=quote.id, expected_revision=quote.cart_revision),
            )
            await cancel_order(
                db, owner, order.id, carts.EditRevision(expected_revision=order.revision), uuid4()
            )
            print(
                "PASS: reviewed local mixed-rate inclusive profiles preserve "
                "bundle total and checkout"
            )
        finally:
            await db.rollback()


if __name__ == "__main__":
    asyncio.run(main())

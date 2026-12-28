"""Create one real blocked local demo assembly; replay-safe."""

import asyncio
from uuid import UUID

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.db.session import SessionFactory
from app.modules.catalogue.commands import authorize, claim
from app.modules.catalogue.models import ProductVersion, Sku, SkuComboComponent
from app.modules.identity.authorization import ActorContext, PermissionCode
from app.modules.inventory.assembly import Assemble, assemble
from app.modules.inventory.models import Lot

STORE = UUID("51f0b227-f868-465d-9ad5-6782bea264ef")
ACTOR = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")
KEY = UUID("ad3e4a39-5816-42d6-8979-b9acd5db08c1")


async def main():
    assert settings.app_env == "local"
    async with SessionFactory() as db:
        await authorize(
            db, ActorContext(ACTOR, mfa_verified=True), STORE, PermissionCode.QUARANTINE_DECIDE
        )
        version = await db.scalar(
            select(ProductVersion).join(Sku).where(Sku.sku_code == "DEMO-COMBO-5")
        )
        parts = list(
            await db.scalars(
                select(SkuComboComponent)
                .where(SkuComboComponent.combo_sku_id == version.sku_id)
                .order_by(SkuComboComponent.component_sku_id)
            )
        )
        lots = []
        for part in parts:
            lot = await db.scalar(
                select(Lot)
                .where(
                    Lot.store_id == STORE,
                    Lot.sku_id == part.component_sku_id,
                    Lot.status == "LIVE",
                    Lot.sellable_on_hand - Lot.reserved >= part.quantity,
                )
                .order_by(Lot.id)
                .limit(1)
            )
            assert lot
            lots.append(lot)
        body = Assemble(
            product_version_id=version.id,
            destination_bin_id=lots[0].bin_id,
            quantity=1,
            sources=[{"lot_id": lot.id, "bin_id": lot.bin_id} for lot in lots],
        )
        command = await claim(db, ACTOR, KEY, f"assemble:{STORE}", body.model_dump(mode="json"))
        if command.result is None:
            result = await assemble(db, STORE, ACTOR, KEY, body)
            command.result = result.model_dump(mode="json")
        print("Local demo assembly:", command.result)
        await db.commit()


if __name__ == "__main__":
    asyncio.run(main())

"""Local rollback-only assembly, source lineage and reversal test."""

import asyncio
from uuid import UUID, uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.catalogue.models import ProductVersion, Sku, SkuComboComponent
from app.modules.inventory.assembly import Assemble, ReverseAssembly, assemble, reverse
from app.modules.inventory.models import AssemblyInput, Lot, StockMovement, StoreInventory

STORE = UUID("51f0b227-f868-465d-9ad5-6782bea264ef")
MANAGER = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")


async def main():
    assert settings.app_env == "local"
    async with SessionFactory() as db:
        try:
            version = await db.scalar(
                select(ProductVersion).join(Sku).where(Sku.sku_code == "DEMO-COMBO-5")
            )
            recipe = list(
                await db.scalars(
                    select(SkuComboComponent).where(
                        SkuComboComponent.combo_sku_id == version.sku_id
                    )
                )
            )
            lots = []
            before = {}
            for part in recipe:
                lot = await db.scalar(
                    select(Lot).where(
                        Lot.store_id == STORE,
                        Lot.sku_id == part.component_sku_id,
                        Lot.sellable_on_hand - Lot.reserved >= part.quantity,
                        Lot.status == "LIVE",
                    )
                )
                assert lot
                lots.append(lot)
                summary = await db.get(StoreInventory, (STORE, lot.sku_id))
                before[lot.sku_id] = summary.physical_on_hand
            parent = await db.get(StoreInventory, (STORE, version.sku_id))
            parent_before = parent.physical_on_hand
            response = await assemble(
                db,
                STORE,
                MANAGER,
                uuid4(),
                Assemble(
                    product_version_id=version.id,
                    destination_bin_id=lots[0].bin_id,
                    quantity=1,
                    sources=[{"lot_id": lot.id, "bin_id": lot.bin_id} for lot in lots],
                ),
            )
            output = await db.get(Lot, response.lot_id)
            assert output.stock_receipt_id is None and output.assembly_id == response.assembly_id
            assert output.blocked_on_hand == 1 and output.sellable_on_hand == 0
            assert (
                await db.get(StoreInventory, (STORE, version.sku_id))
            ).physical_on_hand == parent_before + 1
            inputs = list(
                await db.scalars(
                    select(AssemblyInput).where(AssemblyInput.assembly_id == response.assembly_id)
                )
            )
            assert len(inputs) == len(recipe) and sum(i.quantity for i in inputs) == sum(
                p.quantity for p in recipe
            )
            for part in recipe:
                assert (
                    await db.get(StoreInventory, (STORE, part.component_sku_id))
                ).physical_on_hand == before[part.component_sku_id] - part.quantity
            movements = list(
                await db.scalars(
                    select(StockMovement).where(StockMovement.operation_id == response.assembly_id)
                )
            )
            assert len(movements) == len(recipe) + 1
            print("PASS: real components consumed; blocked output and lot lineage recorded")
            from app.modules.inventory.assembly import validate_output
            from app.modules.inventory.exceptions import record_safety_hold

            other = uuid4()
            try:
                await validate_output(db, output, MANAGER)
            except CommandProblem as exc:
                assert exc.code == "MAKER_CHECKER_VIOLATION"
            else:
                raise AssertionError("Self review permitted")
            await validate_output(db, output, other)
            print("PASS: independent source review and maker exclusion")
            async with db.begin_nested() as tx:
                await record_safety_hold(db, lots[0], "RECALL", uuid4())
                await db.flush()
                assert output.safety_hold
                try:
                    await validate_output(db, output, other)
                except CommandProblem as exc:
                    assert exc.code == "ASSEMBLY_UNAVAILABLE"
                else:
                    raise AssertionError("Recalled output allowed")
                await tx.rollback()
            await db.refresh(output)
            for lot in lots:
                await db.refresh(lot)
            print("PASS: source recall propagates and prevents release")
            reverted = await reverse(
                db,
                STORE,
                MANAGER,
                uuid4(),
                response.assembly_id,
                ReverseAssembly(confirmed_intact=True),
            )
            assert reverted.state == "REVERSED" and output.physical_on_hand == 0
            for part in recipe:
                assert (
                    await db.get(StoreInventory, (STORE, part.component_sku_id))
                ).physical_on_hand == before[part.component_sku_id]
            assert (
                await db.get(StoreInventory, (STORE, version.sku_id))
            ).physical_on_hand == parent_before
            try:
                await reverse(
                    db,
                    STORE,
                    MANAGER,
                    uuid4(),
                    response.assembly_id,
                    ReverseAssembly(confirmed_intact=True),
                )
            except CommandProblem as exc:
                assert exc.code == "ASSEMBLY_ALREADY_REVERSED"
            else:
                raise AssertionError("Duplicate reversal accepted")
            print("PASS: exact source lots restored and repeat reversal rejected")
        finally:
            await db.rollback()


if __name__ == "__main__":
    asyncio.run(main())

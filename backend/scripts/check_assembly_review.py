import asyncio
from uuid import uuid4

from pydantic import ValidationError
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.catalogue.models import ProductVersion, Sku, SkuComboComponent
from app.modules.catalogue.router import LotVerificationBody, lot_verification, review_lot
from app.modules.identity.authorization import ActorContext
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.inventory.assembly import Assemble, assemble
from app.modules.inventory.models import Lot
from scripts.check_combo_assembly import MANAGER, STORE


async def run():
    assert settings.app_env == "local"
    async with SessionFactory() as outer:
        conn = await outer.connection()
        async with AsyncSession(
            bind=conn, join_transaction_mode="create_savepoint", expire_on_commit=False
        ) as db:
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
            assert version.created_by != MANAGER
            result = await assemble(
                db,
                STORE,
                version.created_by,
                uuid4(),
                Assemble(
                    product_version_id=version.id,
                    destination_bin_id=lots[0].bin_id,
                    quantity=1,
                    sources=[{"lot_id": lot.id, "bin_id": lot.bin_id} for lot in lots],
                ),
            )
            actor = ActorContext(MANAGER, True)
            review = await review_lot(result.lot_id, STORE, actor, db)
            assert (
                review.assembly
                and not review.assembly.blocked
                and len(review.assembly.sources) == len(recipe)
            )
            assert (await review_lot(lots[0].id, STORE, actor, db)).assembly is None
            evidence = EvidenceObject(
                store_id=STORE,
                uploaded_by=MANAGER,
                category="LOT",
                object_key="test/" + str(uuid4()),
                content_type="image/jpeg",
                size_bytes=1,
                checksum_sha256="a" * 64,
            )
            db.add(evidence)
            await db.flush()
            args = dict(
                store_id=STORE,
                reason="Rollback test of assembly quality checks",
                expected_decision_id=None,
                evidence_ids=[evidence.id],
            )

            async def call(action, key):
                return await lot_verification(
                    result.lot_id, action, LotVerificationBody(**args), key, actor, db
                )

            try:
                await call("verify", uuid4())
            except CommandProblem as e:
                assert e.code == "ASSEMBLY_CHECK_REQUIRED", e.code
            else:
                raise AssertionError("Missing packing check accepted")
            args["packing_check"] = dict(
                assembly_id=result.assembly_id,
                components_checked=True,
                dates_checked=True,
                packing_checked=False,
            )
            try:
                LotVerificationBody(**args)
            except ValidationError:
                pass
            else:
                raise AssertionError("Incomplete packing check accepted")
            args["packing_check"]["packing_checked"] = True
            key = uuid4()
            verified = await call("verify", key)
            assert verified == await call("verify", key)
            args["expected_decision_id"] = verified.decision_id
            key = uuid4()
            released = await call("release", key)
            assert released.moved_quantity == 1 and released == await call("release", key)
            print(
                "PASS: component review, standard receipt, missing checks, "
                "independent verification, release and replay"
            )
        await outer.rollback()
        assert await outer.get(Lot, result.lot_id) is None
        print("PASS: test assembly rolled back")


if __name__ == "__main__":
    asyncio.run(run())

from collections.abc import AsyncIterator
from uuid import uuid4

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select, text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.core.config import settings
from app.db.session import get_db_session
from app.main import app
from app.modules.catalogue.models import Product, ProductLabelVersion, ProductVersion, Sku, Supplier
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import ActorContext, RoleCode
from app.modules.identity.models import User
from app.modules.identity.router import get_staff_actor
from app.modules.inventory.models import Bin, Lot, StockMovement, StockReceipt, StoreInventory
from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission
from app.modules.platform.models import LegalEntity, Store

RECEIPTS = f"{settings.api_v1_prefix}/staff/receipts"


async def test_receipt_writes_blocked_stock_and_replays_once(
    database_connection: AsyncConnection,
) -> None:
    async with AsyncSession(
        bind=database_connection, join_transaction_mode="create_savepoint"
    ) as db:
        async with db.begin():
            entity = LegalEntity(code="WHITE", legal_name="White Cloud")
            supplier = Supplier(code="TEST", name="Test supplier")
            receiver = User(account_type="STAFF")
            manager = User(account_type="STAFF")
            db.add_all([entity, supplier, receiver, manager])
            await db.flush()
            store = Store(legal_entity_id=entity.id, code="FIRST", name="First store")
            other = Store(legal_entity_id=entity.id, code="SECOND", name="Second store")
            product = Product(created_by=receiver.id)
            db.add_all([store, other, product])
            await db.flush()
            bin_record = Bin(store_id=store.id, code="HOLD-01")
            other_bin = Bin(store_id=other.id, code="HOLD-01")
            sku = Sku(product_id=product.id, sku_code="TEST-SKU")
            db.add_all([bin_record, other_bin, sku])
            await db.flush()
            label = ProductLabelVersion(
                sku_id=sku.id, version=1, is_packaged_food=True, created_by=receiver.id
            )
            db.add(label)
            await db.flush()
            version = ProductVersion(
                sku_id=sku.id,
                label_version_id=label.id,
                version=1,
                name="Test pack",
                created_by=receiver.id,
            )
            db.add(version)
            await grant_role(
                db,
                user_id=receiver.id,
                role=RoleCode.RECEIVER,
                request_id=uuid4(),
                store_id=store.id,
            )
            await grant_role(
                db,
                user_id=manager.id,
                role=RoleCode.MANAGER,
                request_id=uuid4(),
                store_id=store.id,
            )
            actor = ActorContext(manager.id, mfa_verified=True)
            request = ReceiptSubmission(
                store_id=store.id,
                supplier_id=supplier.id,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=version.id,
                        bin_id=bin_record.id,
                        batch_no="LOT-01",
                        pack_mrp_paise=12000,
                        quantity=10,
                    )
                ],
            )
            wrong_bin_id = other_bin.id
            receiver_id = receiver.id

        async def override_db() -> AsyncIterator[AsyncSession]:
            async with AsyncSession(
                bind=database_connection, join_transaction_mode="create_savepoint"
            ) as session:
                yield session

        async def override_actor() -> ActorContext:
            return actor

        app.dependency_overrides[get_db_session] = override_db
        app.dependency_overrides[get_staff_actor] = override_actor
        try:
            payload = request.model_dump(mode="json")
            async with AsyncClient(
                transport=ASGITransport(app=app), base_url="http://test"
            ) as client:
                assert (await client.post(RECEIPTS, json=payload)).status_code == 403
                actor = ActorContext(receiver_id)
                assert (
                    await client.post(RECEIPTS, json=payload | {"store_id": str(uuid4())})
                ).status_code == 403
                invalid = payload | {"lines": [payload["lines"][0] | {"bin_id": str(wrong_bin_id)}]}
                assert (await client.post(RECEIPTS, json=invalid)).status_code == 422

                first = await client.post(RECEIPTS, json=payload)
                assert first.status_code == 201
                replay = await client.post(RECEIPTS, json=payload)
                assert replay.status_code == 201
                assert replay.json() == first.json()
                changed = payload | {"lines": [payload["lines"][0] | {"quantity": 2}]}
                assert (await client.post(RECEIPTS, json=changed)).status_code == 409
                second = await client.post(
                    RECEIPTS, json=changed | {"client_event_id": str(uuid4())}
                )
                assert second.status_code == 201
        finally:
            app.dependency_overrides.pop(get_staff_actor)
            app.dependency_overrides.pop(get_db_session)

    assert await database_connection.scalar(select(func.count()).select_from(StockReceipt)) == 2
    physical, blocked, sellable = (
        await database_connection.execute(
            select(
                StoreInventory.physical_on_hand,
                StoreInventory.blocked_on_hand,
                StoreInventory.sellable_on_hand,
            )
        )
    ).one()
    assert (physical, blocked, sellable) == (12, 12, 0)
    assert set(await database_connection.scalars(select(Lot.status))) == {"PENDING"}
    assert sorted(await database_connection.scalars(select(StockMovement.physical_delta))) == [
        2,
        10,
    ]

    with pytest.raises(DBAPIError, match="Stock movements are append-only"):
        async with database_connection.begin_nested():
            await database_connection.execute(text("DELETE FROM stock_movements"))

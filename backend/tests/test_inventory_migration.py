from datetime import date, timedelta
from uuid import uuid4

from conftest import historical_schema
from sqlalchemy import text
from sqlalchemy.engine import Connection
from test_publication import Scenario, Sessions
from test_publication import scenario as publication_scenario

from alembic import command
from app.modules.identity.authorization import ActorContext
from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission, post_receipt

scenario = publication_scenario


async def test_upgrade_from_0009_preserves_known_and_unknown_blocked_custody(
    scenario: Scenario,
    concurrent_sessions: Sessions,
) -> None:
    s = scenario
    async with concurrent_sessions() as db:
        receipt = await post_receipt(
            db,
            ActorContext(s.receiver),
            ReceiptSubmission(
                store_id=s.store,
                supplier_id=s.supplier,
                client_event_id=uuid4(),
                lines=[
                    ReceiptLine(
                        product_version_id=s.version,
                        bin_id=s.bin_id,
                        batch_no="LEGACY",
                        pack_mrp_paise=5000,
                        quantity=5,
                        expires_on=date.today() + timedelta(days=30),
                    )
                ],
            ),
        )
        legacy = receipt.lot_ids[0]
        await db.flush()

    def verify(connection: Connection) -> None:
        with historical_schema(
            connection, "0009_product_ingestion", "stock_movements", "store_inventory"
        ) as config:
            connection.execute(
                text("UPDATE lots SET blocked_cause = 'UNCLASSIFIED' WHERE id = :id"),
                {"id": legacy},
            )
            before = connection.execute(
                text(
                    "SELECT id, lot_id, physical_delta, blocked_delta "
                    "FROM stock_movements ORDER BY id"
                )
            ).all()
            command.upgrade(config, "head")
            assert dict(
                connection.execute(text("SELECT lot_id, cause FROM blocked_custody")).all()
            ) == {s.lot: "RECEIVING", legacy: "UNCLASSIFIED"}
            assert dict(
                connection.execute(text("SELECT lot_id, quantity FROM blocked_custody")).all()
            ) == {s.lot: 12, legacy: 5}
            assert (
                connection.scalar(
                    text("SELECT sum(physical_on_hand) FROM lot_bin_balances WHERE bin_id = :bin"),
                    {"bin": s.bin_id},
                )
                == 17
            )
            assert (
                connection.execute(
                    text(
                        "SELECT id, lot_id, physical_delta, blocked_delta"
                        " FROM stock_movements ORDER BY id"
                    )
                ).all()
                == before
            )
            command.check(config)

    async with concurrent_sessions() as db:
        await (await db.connection()).run_sync(verify)

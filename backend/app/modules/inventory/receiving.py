import json
from collections import Counter
from datetime import date
from hashlib import sha256
from typing import Annotated, Self
from uuid import UUID, uuid4

from pydantic import BaseModel, Field, StringConstraints, model_validator
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.audit.service import record_event
from app.modules.catalogue.locks import lock_sku
from app.modules.catalogue.receiving import (
    get_receiving_versions,
    is_active_supplier,
    is_receiving_version_withdrawn,
    physical_receipt_allowed,
)
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.ingestion.suppliers import ReceiptReferenceStatus, receipt_reference_status
from app.modules.inventory.custody import initialize_receiving_custody
from app.modules.inventory.models import Bin, Lot, StockMovement, StockReceipt, StoreInventory
from app.modules.platform.stores import is_active_store


class ReceiptLine(BaseModel):
    product_version_id: UUID
    bin_id: UUID
    batch_no: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    manufactured_on: date | None = None
    expires_on: date | None = None
    pack_mrp_paise: int = Field(ge=0, le=1_000_000_000_000, strict=True)
    quantity: int = Field(gt=0, le=1_000_000, strict=True)

    @model_validator(mode="after")
    def validate_dates(self) -> Self:
        if self.manufactured_on and self.expires_on and self.manufactured_on > self.expires_on:
            raise ValueError("Manufacture date must precede or equal expiry date")
        return self


class ReceiptSubmission(BaseModel):
    store_id: UUID
    supplier_id: UUID
    client_event_id: UUID
    supplier_invoice_ref: (
        Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
        | None
    ) = None
    lines: list[ReceiptLine] = Field(min_length=1, max_length=200)


class PostedReceipt(BaseModel):
    receipt_id: UUID
    lot_ids: list[UUID]


class ReceiptConflict(ValueError):
    pass


class InvalidReceipt(ValueError):
    pass


async def _replayed_receipt(
    db: AsyncSession, request: ReceiptSubmission, fingerprint: str
) -> PostedReceipt | None:
    receipt = await db.scalar(
        select(StockReceipt).where(
            StockReceipt.store_id == request.store_id,
            StockReceipt.client_event_id == request.client_event_id,
        )
    )
    if receipt is None:
        return None
    if receipt.request_fingerprint != fingerprint:
        raise ReceiptConflict("This receipt event ID has already been used")
    lots = await db.scalars(
        select(Lot.id).where(Lot.stock_receipt_id == receipt.id).order_by(Lot.line_number)
    )
    return PostedReceipt(receipt_id=receipt.id, lot_ids=list(lots))


async def _add_to_store_inventory(
    db: AsyncSession, store_id: UUID, quantities: Counter[UUID]
) -> None:
    for sku_id in sorted(quantities):
        await lock_sku(db, sku_id)
    for sku_id, quantity in sorted(quantities.items()):
        row = insert(StoreInventory).values(
            store_id=store_id, sku_id=sku_id, physical_on_hand=quantity, blocked_on_hand=quantity
        )
        await db.execute(
            row.on_conflict_do_update(
                index_elements=[StoreInventory.store_id, StoreInventory.sku_id],
                set_={
                    "physical_on_hand": StoreInventory.physical_on_hand + quantity,
                    "blocked_on_hand": StoreInventory.blocked_on_hand + quantity,
                    "version": StoreInventory.version + 1,
                },
            )
        )


async def post_receipt(
    db: AsyncSession, actor: ActorContext, request: ReceiptSubmission
) -> PostedReceipt:
    """Post a receipt into blocked custody in the caller's database transaction."""
    if not await has_permission(
        db, actor, PermissionCode.RECEIPT_SUBMIT, store_id=request.store_id
    ):
        raise PermissionError("An assigned Receiver must submit the receipt")

    payload = request.model_dump(mode="json") | {"received_by": str(actor.user_id)}
    fingerprint = sha256(json.dumps(payload, sort_keys=True).encode()).hexdigest()
    replay = await _replayed_receipt(db, request, fingerprint)
    if replay is not None:
        return replay

    if not await is_active_store(db, request.store_id):
        raise InvalidReceipt("Store is unavailable for receiving")
    if not await is_active_supplier(db, request.supplier_id):
        raise InvalidReceipt("Supplier is unavailable for receiving")
    bin_ids = {line.bin_id for line in request.lines}
    bins = await db.scalars(
        select(Bin.id).where(Bin.id.in_(bin_ids), Bin.store_id == request.store_id, Bin.is_active)
    )
    if set(bins) != bin_ids:
        raise InvalidReceipt("All bins must be active in the receiving store")
    version_ids = {line.product_version_id for line in request.lines}
    versions = await get_receiving_versions(db, version_ids)
    if versions.keys() != version_ids:
        raise InvalidReceipt("One or more product versions are unavailable for receiving")
    # Serialize receipt acceptance with a Receiver withdrawal and Manager decisions.
    for sku_id in sorted({sku_id for sku_id, _ in versions.values()}):
        await lock_sku(db, sku_id)
    for sku_id, _ in versions.values():
        if not await physical_receipt_allowed(db, sku_id):
            raise InvalidReceipt("Virtual combos cannot receive physical stock")
    for version_id in version_ids:
        if await is_receiving_version_withdrawn(db, request.store_id, version_id):
            raise InvalidReceipt(
                "Product registration was withdrawn; register it again before receiving."
            )
    reference_status = await receipt_reference_status(
        db,
        request.store_id,
        request.supplier_id,
        request.supplier_invoice_ref,
        {sku_id for sku_id, _ in versions.values()},
    )
    if reference_status == ReceiptReferenceStatus.MISMATCH:
        raise InvalidReceipt(
            "Purchase reference does not match this supplier and the received products"
        )

    receipt_id = await db.scalar(
        insert(StockReceipt)
        .values(
            id=uuid4(),
            store_id=request.store_id,
            supplier_id=request.supplier_id,
            supplier_invoice_ref=request.supplier_invoice_ref,
            received_by=actor.user_id,
            client_event_id=request.client_event_id,
            request_fingerprint=fingerprint,
        )
        .on_conflict_do_nothing(constraint="uq_stock_receipts_client_event")
        .returning(StockReceipt.id)
    )
    if receipt_id is None:
        replay = await _replayed_receipt(db, request, fingerprint)
        if replay is None:
            raise ReceiptConflict("Unable to reconcile the existing receipt event")
        return replay

    quantities: Counter[UUID] = Counter()
    lots: list[Lot] = []
    for sequence, line in enumerate(request.lines, 1):
        sku_id, label_id = versions[line.product_version_id]
        quantities[sku_id] += line.quantity
        lots.append(
            Lot(
                stock_receipt_id=receipt_id,
                line_number=sequence,
                store_id=request.store_id,
                sku_id=sku_id,
                label_version_id=label_id,
                bin_id=line.bin_id,
                product_version_id=line.product_version_id,
                batch_no=line.batch_no,
                manufactured_on=line.manufactured_on,
                expires_on=line.expires_on,
                pack_mrp_paise=line.pack_mrp_paise,
                physical_on_hand=line.quantity,
                blocked_on_hand=line.quantity,
                blocked_cause="RECEIVING",
            )
        )
    await _add_to_store_inventory(db, request.store_id, quantities)
    db.add_all(lots)
    await db.flush()

    for lot in lots:
        await initialize_receiving_custody(db, lot)
        db.add(
            StockMovement(
                lot_id=lot.id,
                operation_id=receipt_id,
                sequence=lot.line_number,
                actor_user_id=actor.user_id,
                kind="RECEIPT",
                reason="PENDING_VERIFICATION",
                physical_delta=lot.physical_on_hand,
                blocked_delta=lot.blocked_on_hand,
            )
        )
        record_event(
            db,
            action="inventory.receipt.post",
            outcome="SUCCESS",
            target_type="lot",
            target_id=lot.id,
            actor_user_id=actor.user_id,
            store_id=request.store_id,
            request_id=request.client_event_id,
            facts={
                "receipt_id": str(receipt_id),
                "quantity": str(lot.physical_on_hand),
                "purchase_reference_status": reference_status.value,
            },
        )
    return PostedReceipt(receipt_id=receipt_id, lot_ids=[lot.id for lot in lots])

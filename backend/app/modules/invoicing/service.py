from collections import Counter, defaultdict
from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.customer_support.models import OfflineRefund
from app.modules.delivery.proof_models import DeliveryProof, DoorPayment
from app.modules.invoicing.models import (
    CreditLine,
    CreditNote,
    DocumentSequence,
    Invoice,
    InvoiceLine,
    InvoicePolicy,
)
from app.modules.notifications.events import enqueue
from app.modules.orders.adjustments import adjusted_payable, tax_for_quantity
from app.modules.orders.carts import Body
from app.modules.orders.lifecycle import lock_order, order_items
from app.modules.payments.models import PaymentCapture, RefundRequest
from app.modules.platform.models import LegalEntity, Store
from app.modules.platform.stores import lock_operating_store
from app.modules.taxation.models import TaxClassification

Money = Annotated[int, Field(strict=True, ge=0, le=10**12)]


class PolicyInput(Body):
    expected_revision: int = Field(strict=True, ge=0)
    registration_ref: str = Field(min_length=1, max_length=120)
    gstin: str = Field(pattern=r"^[0-9A-Z]{15}$")
    billing_address: str = Field(min_length=8, max_length=500)
    invoice_series: str = Field(pattern=r"^[A-Z0-9]{1,12}$")
    credit_series: str = Field(pattern=r"^[A-Z0-9]{1,12}$")
    fiscal_start_month: int = Field(strict=True, ge=1, le=12)
    review_ref: str = Field(min_length=4, max_length=120)


class PolicyRef(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    revision: int


class InvoiceRef(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    number: str
    total_paise: int
    issued_at: datetime


class InvoiceLineView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_item_id: UUID
    description: str
    quantity: int
    unit_price_paise: int
    gross_paise: int
    tax_snapshot: dict


class InvoiceDocument(InvoiceRef):
    seller_snapshot: dict
    address_snapshot: dict
    supply_snapshot: dict
    delivery_snapshot: dict
    payment_method: str
    lines: list[InvoiceLineView]


class TaxCredit(Body):
    taxable_paise: Money = 0
    cgst_paise: Money = 0
    sgst_paise: Money = 0
    igst_paise: Money = 0
    cess_paise: Money = 0

    @property
    def amount(self) -> int:
        return sum(self.model_dump().values())


class CreditItem(Body):
    invoice_line_id: UUID
    quantity: int = Field(strict=True, ge=0)
    tax: TaxCredit


class CreditInput(Body):
    refund_id: UUID | None = None
    offline_refund_id: UUID | None = None
    reason: str = Field(min_length=4, max_length=120)
    review_ref: str = Field(min_length=4, max_length=120)
    delivery: TaxCredit = Field(default_factory=TaxCredit)
    items: list[CreditItem] = Field(default_factory=list, max_length=50)


class CreditView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    invoice_id: UUID
    number: str
    reason: str
    amount_paise: int
    issued_at: datetime


async def approve_policy(
    db: AsyncSession, store_id: UUID, actor: UUID, key: UUID, body: PolicyInput
) -> PolicyRef:
    await lock_operating_store(db, store_id)
    current = await _policy(db, store_id)
    revision = current.revision if current else 0
    if revision != body.expected_revision:
        raise CommandProblem(409, "INVOICE_POLICY_REVISION_CONFLICT")
    if body.invoice_series == body.credit_series:
        raise CommandProblem(422, "INVOICE_SERIES_MUST_DIFFER")
    row = InvoicePolicy(
        store_id=store_id,
        revision=revision + 1,
        approved_by=actor,
        **body.model_dump(exclude={"expected_revision"}),
    )
    db.add(row)
    await db.flush()
    record_event(
        db,
        action="invoice.policy.approve",
        outcome="SUCCESS",
        target_type="invoice_policy",
        target_id=row.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
    )
    return PolicyRef.model_validate(row)


async def _policy(db: AsyncSession, store_id: UUID) -> InvoicePolicy | None:
    return await db.scalar(
        select(InvoicePolicy)
        .where(InvoicePolicy.store_id == store_id)
        .order_by(InvoicePolicy.revision.desc())
        .limit(1)
    )


async def _number(
    db: AsyncSession, store: Store, policy: InvoicePolicy, series: str, now: datetime
) -> str:
    local = now.astimezone(ZoneInfo(store.timezone))
    year = local.year - (local.month < policy.fiscal_start_month)
    value = await db.scalar(
        insert(DocumentSequence)
        .values(entity_id=store.legal_entity_id, series=series, fiscal_year=year, last_number=1)
        .on_conflict_do_update(
            index_elements=[
                DocumentSequence.entity_id,
                DocumentSequence.series,
                DocumentSequence.fiscal_year,
            ],
            set_={"last_number": DocumentSequence.last_number + 1},
        )
        .returning(DocumentSequence.last_number)
    )
    return f"{series}-{year}-{value:06d}"


async def issue_invoice(
    db: AsyncSession, store_id: UUID, order_id: UUID, actor: UUID | None, key: UUID
) -> InvoiceRef:
    order = await lock_order(db, order_id, store_id)
    existing = await db.scalar(select(Invoice).where(Invoice.order_id == order_id))
    if existing:
        return InvoiceRef.model_validate(existing)
    policy = await _policy(db, store_id)
    if (
        policy is None
        or policy.registration_ref
        != order.delivery_tax_snapshot["supply"]["seller_registration_ref"]
    ):
        raise CommandProblem(409, "REVIEWED_INVOICE_POLICY_REQUIRED")
    if (
        order.status != "DELIVERED"
        or await db.scalar(
            select(DeliveryProof.attempt_id).where(DeliveryProof.order_id == order.id)
        )
        is None
    ):
        raise CommandProblem(409, "INVOICE_REQUIRES_VERIFIED_DELIVERY")
    store = await db.get(Store, store_id)
    entity = await db.get(LegalEntity, store.legal_entity_id)
    now = datetime.now(UTC)
    items = [item for item in await order_items(db, order.id) if item.fulfilled_quantity > 0]
    lines = [(item, tax_for_quantity(order, item, item.fulfilled_quantity)) for item in items]
    delivery = order.delivery_tax_snapshot["delivery"]
    total = delivery["tax"]["gross_paise"] + sum(tax.gross_paise for _, tax in lines)
    if not lines or total != await adjusted_payable(db, order):
        raise CommandProblem(409, "INVOICE_TOTAL_RECONCILIATION_REQUIRED")
    collection = await db.get(DoorPayment, order.id)
    delivery_classification = await db.get(
        TaxClassification, UUID(delivery["tax"]["classification_id"])
    )
    row = Invoice(
        id=uuid4(),
        order_id=order.id,
        store_id=store_id,
        entity_id=entity.id,
        policy_id=policy.id,
        number=await _number(db, store, policy, policy.invoice_series, now),
        issued_at=now,
        issued_by=actor,
        total_paise=total,
        seller_snapshot={
            "name": entity.legal_name,
            "gstin": policy.gstin,
            "address": policy.billing_address,
        },
        address_snapshot={
            key: order.address_snapshot[key]
            for key in (
                "recipient_name",
                "building",
                "street",
                "locality",
                "city",
                "state",
                "postal_code",
                "country_code",
            )
        },
        supply_snapshot=order.delivery_tax_snapshot["supply"],
        delivery_snapshot=delivery | {"classification_code": delivery_classification.code},
        payment_method=collection.method if collection else "ONLINE",
    )
    db.add(row)
    await db.flush()
    db.add_all(
        InvoiceLine(
            invoice_id=row.id,
            order_item_id=item.id,
            description=item.name,
            quantity=item.fulfilled_quantity,
            unit_price_paise=item.unit_price_paise,
            gross_paise=tax.gross_paise,
            tax_snapshot=tax.model_dump(mode="json"),
        )
        for item, tax in lines
    )
    record_event(
        db,
        action="invoice.auto_issue" if actor is None else "invoice.issue",
        outcome="SUCCESS",
        target_type="invoice",
        target_id=row.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
    )
    enqueue(
        db,
        aggregate_type="invoice",
        aggregate_id=row.id,
        version=1,
        event_type="INVOICE_AVAILABLE",
        customer=order.customer_id,
        store=store_id,
        public_ref=order.public_ref,
    )
    return InvoiceRef.model_validate(row)


async def invoice_document(db: AsyncSession, row: Invoice) -> InvoiceDocument:
    lines = await db.scalars(
        select(InvoiceLine)
        .where(InvoiceLine.invoice_id == row.id)
        .order_by(InvoiceLine.order_item_id)
    )
    return InvoiceDocument.model_validate(
        {
            **InvoiceRef.model_validate(row).model_dump(),
            "seller_snapshot": row.seller_snapshot,
            "address_snapshot": row.address_snapshot,
            "supply_snapshot": row.supply_snapshot,
            "delivery_snapshot": row.delivery_snapshot,
            "payment_method": row.payment_method,
            "lines": [InvoiceLineView.model_validate(line) for line in lines],
        }
    )


def _credit_fits(prior: Counter, addition: TaxCredit, source: dict) -> bool:
    return all(
        prior[key] + amount <= source.get(key, 0) for key, amount in addition.model_dump().items()
    )


async def issue_credit(
    db: AsyncSession, store_id: UUID, invoice_id: UUID, actor: UUID, key: UUID, body: CreditInput
) -> CreditView:
    invoice = await db.get(Invoice, invoice_id)
    if invoice is None or invoice.store_id != store_id:
        raise CommandProblem(404, "INVOICE_NOT_FOUND")
    await lock_order(db, invoice.order_id, store_id)
    settled = await _credit_basis(db, invoice, body)
    amount = body.delivery.amount + sum(line.tax.amount for line in body.items)
    if amount != settled:
        raise CommandProblem(409, "CREDIT_NOTE_REFUND_AMOUNT_MISMATCH")
    item_inputs = {line.invoice_line_id: line for line in body.items}
    if len(item_inputs) != len(body.items):
        raise CommandProblem(422, "CREDIT_NOTE_DUPLICATE_ITEM")
    prior_delivery = Counter()
    for past in await db.scalars(select(CreditNote).where(CreditNote.invoice_id == invoice.id)):
        prior_delivery.update(past.delivery_adjustment)
    if not _credit_fits(prior_delivery, body.delivery, invoice.delivery_snapshot["tax"]):
        raise CommandProblem(409, "CREDIT_NOTE_DELIVERY_LIMIT")
    original = {
        line.id: line
        for line in await db.scalars(
            select(InvoiceLine).where(
                InvoiceLine.invoice_id == invoice.id, InvoiceLine.id.in_(item_inputs)
            )
        )
    }
    if set(original) != set(item_inputs):
        raise CommandProblem(404, "INVOICE_LINE_NOT_FOUND")
    prior_lines = defaultdict(Counter)
    prior_units = Counter()
    for past_line in await db.scalars(
        select(CreditLine).where(CreditLine.invoice_line_id.in_(item_inputs))
    ):
        prior_lines[past_line.invoice_line_id].update(past_line.adjustment)
        prior_units[past_line.invoice_line_id] += past_line.quantity
    for line_id, line in item_inputs.items():
        source = original[line_id]
        if line.quantity + prior_units[line_id] > source.quantity or not _credit_fits(
            prior_lines[line_id], line.tax, source.tax_snapshot
        ):
            raise CommandProblem(409, "CREDIT_NOTE_LINE_LIMIT")
    policy = await db.get(InvoicePolicy, invoice.policy_id)
    store = await db.get(Store, store_id)
    now = datetime.now(UTC)
    row = CreditNote(
        id=uuid4(),
        invoice_id=invoice.id,
        entity_id=invoice.entity_id,
        refund_id=body.refund_id,
        offline_refund_id=body.offline_refund_id,
        number=await _number(db, store, policy, policy.credit_series, now),
        issued_by=actor,
        issued_at=now,
        amount_paise=amount,
        reason=body.reason,
        review_ref=body.review_ref,
        delivery_adjustment=body.delivery.model_dump(),
    )
    db.add(row)
    await db.flush()
    db.add_all(
        CreditLine(
            credit_id=row.id,
            invoice_line_id=line_id,
            quantity=line.quantity,
            adjustment=line.tax.model_dump(),
        )
        for line_id, line in item_inputs.items()
    )
    record_event(
        db,
        action="invoice.credit_note.issue",
        outcome="SUCCESS",
        target_type="credit_note",
        target_id=row.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
    )
    return CreditView.model_validate(row)


async def _credit_basis(db: AsyncSession, invoice: Invoice, body: CreditInput) -> int:
    if (body.refund_id is None) == (body.offline_refund_id is None):
        raise CommandProblem(422, "CREDIT_NOTE_REQUIRES_ONE_REFUND_REFERENCE")
    if body.offline_refund_id is not None:
        if await db.scalar(
            select(CreditNote.id).where(CreditNote.offline_refund_id == body.offline_refund_id)
        ):
            raise CommandProblem(409, "CREDIT_NOTE_ALREADY_ISSUED")
        offline = await db.get(OfflineRefund, body.offline_refund_id)
        if offline is None or offline.order_id != invoice.order_id or offline.confirmed_at is None:
            raise CommandProblem(409, "CREDIT_NOTE_REQUIRES_SETTLED_REFUND")
        return offline.amount_paise
    if await db.scalar(select(CreditNote.id).where(CreditNote.refund_id == body.refund_id)):
        raise CommandProblem(409, "CREDIT_NOTE_ALREADY_ISSUED")
    refund = await db.get(RefundRequest, body.refund_id)
    capture = await db.get(PaymentCapture, refund.capture_id) if refund else None
    if (
        not refund
        or not capture
        or capture.order_id != invoice.order_id
        or capture.outcome != "CONFIRMED"
        or refund.state != "SETTLED"
    ):
        raise CommandProblem(409, "CREDIT_NOTE_REQUIRES_SETTLED_REFUND")
    if refund.reason == "SHORTAGE" and refund.created_at <= invoice.issued_at:
        raise CommandProblem(409, "SHORTAGE_ALREADY_REFLECTED_ON_INVOICE")
    return refund.amount_paise

from base64 import b64encode
from html import escape
from pathlib import Path
from uuid import UUID

from fastapi import APIRouter, Depends
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.invoicing import service
from app.modules.invoicing.models import CreditLine, CreditNote, Invoice, InvoiceLine
from app.modules.orders.carts import Body
from app.modules.orders.lifecycle import owner_order
from app.modules.orders.router import Limit, _customer, _staff

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["invoicing"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)

PRINT_MARK = b64encode(Path(__file__).with_name("brand_invoice.png").read_bytes()).decode("ascii")


@router.post("/admin/stores/{store_id}/invoice-policies", status_code=201)
async def policy(
    store_id: UUID, body: service.PolicyInput, key: RequestId, db: Db, actor: Actor
) -> service.PolicyRef:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"invoice:{store_id}:policy",
        body,
        service.PolicyRef,
        lambda: service.approve_policy(db, store_id, actor.user_id, key, body),
    )


@router.post("/manager/stores/{store_id}/orders/{order_id}/invoice", status_code=201)
async def issue(
    store_id: UUID, order_id: UUID, key: RequestId, db: Db, actor: Actor
) -> service.InvoiceRef:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"invoice:{order_id}:issue",
        Body(),
        service.InvoiceRef,
        lambda: service.issue_invoice(db, store_id, order_id, actor.user_id, key),
    )


async def _invoice(db: Db, order_id: UUID) -> Invoice:
    row = await db.scalar(select(Invoice).where(Invoice.order_id == order_id))
    if row is None:
        raise CommandProblem(404, "INVOICE_NOT_FOUND")
    return row


@router.get("/orders/{order_id}/invoice")
async def read(order_id: UUID, db: Db, actor: Customer) -> service.InvoiceDocument:
    await _customer(db, actor, orders=True)
    await owner_order(db, actor.user_id, order_id)
    return await service.invoice_document(db, await _invoice(db, order_id))


@router.get("/orders/{order_id}/invoice/print", response_class=HTMLResponse)
async def print_invoice(order_id: UUID, db: Db, actor: Customer) -> HTMLResponse:
    await _customer(db, actor, orders=True)
    await owner_order(db, actor.user_id, order_id)
    invoice = await service.invoice_document(db, await _invoice(db, order_id))
    return _render_invoice(invoice)


def _money(amount: int) -> str:
    return f"INR {amount // 100}.{amount % 100:02d}"


def _render_invoice(invoice: service.InvoiceDocument) -> HTMLResponse:
    seller = invoice.seller_snapshot
    delivery = invoice.delivery_snapshot["tax"]
    rows = [
        "<tr>"
        f"<td>{escape(line.description)}</td><td>{escape(line.tax_snapshot.get('hsn') or '')}</td>"
        f"<td>{line.quantity}</td><td>{_money(line.tax_snapshot['taxable_paise'])}</td>"
        f"<td>{_money(line.tax_snapshot['tax_paise'])}</td><td>{_money(line.gross_paise)}</td></tr>"
        for line in invoice.lines
    ]
    rows.append(
        f"<tr><td>Delivery</td><td>{escape(invoice.delivery_snapshot['classification_code'])}</td>"
        f"<td>1</td><td>{_money(delivery['taxable_paise'])}</td>"
        f"<td>{_money(delivery['tax_paise'])}</td><td>{_money(delivery['gross_paise'])}</td></tr>"
    )
    buyer = ", ".join(
        invoice.address_snapshot[field]
        for field in (
            "recipient_name",
            "building",
            "street",
            "locality",
            "city",
            "state",
            "postal_code",
        )
    )
    html = (
        '<!doctype html><html lang="en"><meta charset="utf-8">'
        f"<title>Invoice {escape(invoice.number)}</title>"
        "<body>"
        '<header><img width="180" alt="White Cloud Supermarket" '
        f'src="data:image/png;base64,{PRINT_MARK}"></header>'
        f"<h1>Invoice {escape(invoice.number)}</h1><p>Issued {invoice.issued_at.isoformat()}</p>"
        f"<p>{escape(seller['name'])}<br>{escape(seller['address'])}"
        f"<br>GSTIN {escape(seller['gstin'])}</p>"
        f"<p>Ship to {escape(buyer)}</p>"
        "<table><thead><tr><th>Description</th><th>Classification</th><th>Quantity</th>"
        "<th>Taxable amount</th><th>Tax</th><th>Total</th></tr></thead><tbody>"
        + "".join(rows)
        + f"</tbody></table><p>Payable {_money(invoice.total_paise)}</p></body></html>"
    )
    return HTMLResponse(html, headers={"Cache-Control": "private, no-store"})


@router.post("/manager/stores/{store_id}/invoices/{invoice_id}/credit-notes", status_code=201)
async def credit(
    store_id: UUID,
    invoice_id: UUID,
    body: service.CreditInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.CreditView:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"invoice:{invoice_id}:credit",
        body,
        service.CreditView,
        lambda: service.issue_credit(db, store_id, invoice_id, actor.user_id, key, body),
    )


class CreditList(BaseModel):
    items: list[service.CreditView]


class CreditRegisterEntry(service.CreditView):
    order_id: UUID
    invoice_number: str
    refund_id: UUID | None
    offline_refund_id: UUID | None


class CreditLineDetail(BaseModel):
    invoice_line_id: UUID
    description: str
    quantity: int
    tax: service.TaxCredit


class CreditDocument(CreditRegisterEntry):
    delivery: service.TaxCredit
    lines: list[CreditLineDetail]


def _credit_entry(note: CreditNote, invoice: Invoice) -> CreditRegisterEntry:
    return CreditRegisterEntry(
        **service.CreditView.model_validate(note).model_dump(),
        invoice_number=invoice.number,
        order_id=invoice.order_id,
        refund_id=note.refund_id,
        offline_refund_id=note.offline_refund_id,
    )


@router.get("/manager/stores/{store_id}/credit-notes")
async def credit_register(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25
) -> list[CreditRegisterEntry]:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    rows = await db.execute(
        select(CreditNote, Invoice)
        .join(Invoice, CreditNote.invoice_id == Invoice.id)
        .where(Invoice.store_id == store_id)
        .order_by(CreditNote.issued_at.desc(), CreditNote.id)
        .limit(limit)
    )
    return [_credit_entry(note, invoice) for note, invoice in rows]


@router.get("/manager/stores/{store_id}/credit-notes/{credit_id}")
async def credit_document(store_id: UUID, credit_id: UUID, db: Db, actor: Actor) -> CreditDocument:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    row = (
        await db.execute(
            select(CreditNote, Invoice)
            .join(Invoice, CreditNote.invoice_id == Invoice.id)
            .where(CreditNote.id == credit_id, Invoice.store_id == store_id)
        )
    ).one_or_none()
    if row is None:
        raise CommandProblem(404, "CREDIT_NOTE_NOT_FOUND")
    note, invoice = row
    return await _credit_document(db, note, invoice)


async def _credit_document(db: Db, note: CreditNote, invoice: Invoice) -> CreditDocument:
    lines = await db.execute(
        select(CreditLine, InvoiceLine.description)
        .join(InvoiceLine, InvoiceLine.id == CreditLine.invoice_line_id)
        .where(CreditLine.credit_id == note.id, InvoiceLine.invoice_id == invoice.id)
        .order_by(CreditLine.invoice_line_id)
    )
    return CreditDocument(
        **_credit_entry(note, invoice).model_dump(),
        delivery=service.TaxCredit.model_validate(note.delivery_adjustment),
        lines=[
            CreditLineDetail(
                invoice_line_id=line.invoice_line_id,
                description=description,
                quantity=line.quantity,
                tax=service.TaxCredit.model_validate(line.adjustment),
            )
            for line, description in lines
        ],
    )


@router.get(
    "/manager/stores/{store_id}/credit-notes/{credit_id}/print", response_class=HTMLResponse
)
async def print_credit(store_id: UUID, credit_id: UUID, db: Db, actor: Actor) -> HTMLResponse:
    document = await credit_document(store_id, credit_id, db, actor)

    def row(description: str, quantity: int | str, credit: service.TaxCredit) -> str:
        tax = credit.amount - credit.taxable_paise
        return (
            f"<tr><td>{escape(description)}</td><td>{quantity}</td>"
            f"<td>{_money(credit.taxable_paise)}</td><td>{_money(tax)}</td>"
            f"<td>{_money(credit.amount)}</td></tr>"
        )

    html = (
        '<!doctype html><html lang="en"><meta charset="utf-8">'
        f"<title>Credit note {escape(document.number)}</title><body>"
        '<header><img width="180" alt="White Cloud Supermarket" '
        f'src="data:image/png;base64,{PRINT_MARK}"></header>'
        f"<h1>Credit note {escape(document.number)}</h1>"
        f"<p>Issued {document.issued_at.isoformat()}</p>"
        f"<p>Invoice {escape(document.invoice_number)}<br>Order {document.order_id}<br>"
        f"Refund {document.refund_id or document.offline_refund_id}</p>"
        f"<p>{escape(document.reason)}</p>"
        "<table><thead><tr><th>Description</th><th>Quantity</th>"
        "<th>Taxable amount</th><th>Tax</th><th>Credit</th></tr></thead><tbody>"
        + "".join(row(line.description, line.quantity, line.tax) for line in document.lines)
        + row("Delivery", "—", document.delivery)
        + f"</tbody></table><p>Total credit {_money(document.amount_paise)}</p></body></html>"
    )
    return HTMLResponse(html, headers={"Cache-Control": "private, no-store"})


async def _store_invoice(db: Db, actor: Actor, store_id: UUID, order_id: UUID) -> Invoice:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    invoice = await db.scalar(
        select(Invoice).where(Invoice.order_id == order_id, Invoice.store_id == store_id)
    )
    if not invoice:
        raise CommandProblem(404, "INVOICE_NOT_FOUND")
    return invoice


@router.get("/manager/stores/{store_id}/invoices")
async def invoice_register(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25
) -> list[service.InvoiceRef]:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    invoices = await db.scalars(
        select(Invoice)
        .where(Invoice.store_id == store_id)
        .order_by(Invoice.issued_at.desc(), Invoice.id)
        .limit(limit)
    )
    return [service.InvoiceRef.model_validate(invoice) for invoice in invoices]


@router.get("/manager/stores/{store_id}/orders/{order_id}/invoice")
async def staff_invoice(
    store_id: UUID, order_id: UUID, db: Db, actor: Actor
) -> service.InvoiceDocument:
    return await service.invoice_document(db, await _store_invoice(db, actor, store_id, order_id))


@router.get(
    "/manager/stores/{store_id}/orders/{order_id}/invoice/print", response_class=HTMLResponse
)
async def staff_print(store_id: UUID, order_id: UUID, db: Db, actor: Actor) -> HTMLResponse:
    return _render_invoice(await staff_invoice(store_id, order_id, db, actor))


@router.get("/manager/stores/{store_id}/orders/{order_id}/credit-notes")
async def staff_credits(store_id: UUID, order_id: UUID, db: Db, actor: Actor) -> CreditList:
    return await _credit_list(db, await _store_invoice(db, actor, store_id, order_id))


@router.get("/orders/{order_id}/credit-notes")
async def credits(order_id: UUID, db: Db, actor: Customer) -> CreditList:
    await _customer(db, actor, orders=True)
    await owner_order(db, actor.user_id, order_id)
    return await _credit_list(db, await _invoice(db, order_id))


@router.get("/orders/{order_id}/credit-notes/{credit_id}")
async def owned_credit(order_id: UUID, credit_id: UUID, db: Db, actor: Customer) -> CreditDocument:
    await _customer(db, actor, orders=True)
    await owner_order(db, actor.user_id, order_id)
    invoice = await _invoice(db, order_id)
    note = await db.scalar(
        select(CreditNote).where(CreditNote.id == credit_id, CreditNote.invoice_id == invoice.id)
    )
    if not note:
        raise CommandProblem(404, "CREDIT_NOTE_NOT_FOUND")
    return await _credit_document(db, note, invoice)


async def _credit_list(db: Db, invoice: Invoice) -> CreditList:
    rows = await db.scalars(
        select(CreditNote).where(CreditNote.invoice_id == invoice.id).order_by(CreditNote.issued_at)
    )
    return CreditList(items=[service.CreditView.model_validate(row) for row in rows])

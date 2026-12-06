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
from app.modules.invoicing.models import CreditNote, Invoice
from app.modules.orders.carts import Body
from app.modules.orders.lifecycle import owner_order
from app.modules.orders.router import _customer, _staff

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

    def money(amount: int) -> str:
        return f"INR {amount // 100}.{amount % 100:02d}"

    seller = invoice.seller_snapshot
    delivery = invoice.delivery_snapshot["tax"]
    rows = [
        "<tr>"
        f"<td>{escape(line.description)}</td><td>{escape(line.tax_snapshot.get('hsn') or '')}</td>"
        f"<td>{line.quantity}</td><td>{money(line.tax_snapshot['taxable_paise'])}</td>"
        f"<td>{money(line.tax_snapshot['tax_paise'])}</td><td>{money(line.gross_paise)}</td></tr>"
        for line in invoice.lines
    ]
    rows.append(
        f"<tr><td>Delivery</td><td>{escape(invoice.delivery_snapshot['classification_code'])}</td>"
        f"<td>1</td><td>{money(delivery['taxable_paise'])}</td>"
        f"<td>{money(delivery['tax_paise'])}</td><td>{money(delivery['gross_paise'])}</td></tr>"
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
        + f"</tbody></table><p>Payable {money(invoice.total_paise)}</p></body></html>"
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


@router.get("/orders/{order_id}/credit-notes")
async def credits(order_id: UUID, db: Db, actor: Customer) -> CreditList:
    await _customer(db, actor, orders=True)
    await owner_order(db, actor.user_id, order_id)
    invoice = await _invoice(db, order_id)
    rows = await db.scalars(
        select(CreditNote).where(CreditNote.invoice_id == invoice.id).order_by(CreditNote.issued_at)
    )
    return CreditList(items=[service.CreditView.model_validate(row) for row in rows])

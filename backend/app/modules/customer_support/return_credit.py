"""Issue a credit note at resolution only when the settled refund reconciles."""

from collections import Counter

from sqlalchemy import select

from app.core.problems import CommandProblem
from app.modules.customer_support.models import CustomerReturn, OfflineRefund, SupportDecision
from app.modules.invoicing import service as invoices
from app.modules.invoicing.models import CreditNote, Invoice, InvoiceLine
from app.modules.orders.adjustments import tax_for_quantity
from app.modules.orders.models import Order, OrderItem
from app.modules.payments.models import RefundRequest


async def ensure_credit(db, case, actor, key):
    returned = await db.get(CustomerReturn, case.id)
    if not returned or returned.state != "REVIEWED":
        return
    refund = await db.scalar(
        select(RefundRequest)
        .join(SupportDecision, SupportDecision.refund_id == RefundRequest.id)
        .where(SupportDecision.case_id == case.id)
    )
    offline = await db.scalar(select(OfflineRefund).where(OfflineRefund.case_id == case.id))
    if not refund and not offline:
        return
    if refund and offline:
        raise CommandProblem(409, "RETURN_CREDIT_REVIEW_REQUIRED")
    condition = (
        CreditNote.refund_id == refund.id if refund else CreditNote.offline_refund_id == offline.id
    )
    if await db.scalar(select(CreditNote.id).where(condition)):
        return
    amount = refund.amount_paise if refund else offline.amount_paise
    if amount != returned.refund_cap_paise:
        raise CommandProblem(409, "RETURN_CREDIT_REVIEW_REQUIRED")
    order = await db.get(Order, case.order_id)
    invoice = await db.scalar(select(Invoice).where(Invoice.order_id == order.id))
    if invoice is None:
        issued = await invoices.issue_invoice(db, case.store_id, order.id, actor, key)
        invoice = await db.get(Invoice, issued.id)
    # Use original delivered tax snapshots, not current selling prices.
    from app.modules.customer_support.returns import source_lines

    sources = await source_lines(db, order)
    quantities = Counter()
    for line in returned.lines:
        quantities[sources[line["scan_id"]][2].id] += line["quantity"]
    original = {
        line.order_item_id: line
        for line in await db.scalars(
            select(InvoiceLine).where(InvoiceLine.invoice_id == invoice.id)
        )
    }
    items = []
    for item_id, quantity in quantities.items():
        if item_id not in original:
            raise CommandProblem(409, "RETURN_CREDIT_REVIEW_REQUIRED")
        item = await db.get(OrderItem, item_id)
        tax = tax_for_quantity(order, item, quantity)
        components = invoices.TaxCredit(
            **{name: getattr(tax, name) for name in invoices.TaxCredit.model_fields}
        )
        items.append(
            invoices.CreditItem(
                invoice_line_id=original[item_id].id, quantity=quantity, tax=components
            )
        )
    if sum(line.tax.amount for line in items) != amount:
        raise CommandProblem(409, "RETURN_CREDIT_REVIEW_REQUIRED")
    await invoices.issue_credit(
        db,
        case.store_id,
        invoice.id,
        actor,
        key,
        invoices.CreditInput(
            refund_id=refund.id if refund else None,
            offline_refund_id=offline.id if offline else None,
            reason="Post-delivery return",
            review_ref="RETURN-" + str(case.id),
            items=items,
        ),
    )

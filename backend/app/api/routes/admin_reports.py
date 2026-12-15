import csv
from datetime import UTC, date, datetime, time, timedelta
from html import escape
from io import StringIO
from typing import Literal
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends
from fastapi.responses import HTMLResponse, Response

from app.core.problems import CommandProblem
from app.modules.catalogue.router import READ_ERRORS, Actor, Db, WorkflowRoute
from app.modules.delivery.admin_metrics import delivery_report
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.inventory.admin_metrics import inventory_report, wastage_report
from app.modules.invoicing.router import PRINT_MARK
from app.modules.orders.admin_metrics import order_report
from app.modules.orders.router import _staff
from app.modules.payments.admin_metrics import payment_report
from app.modules.platform.stores import assigned_store_context

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["operational reports"],
    responses=READ_ERRORS,
    dependencies=[Depends(private_address_response)],
)
ReportKind = Literal[
    "orders",
    "inventory",
    "stock-exceptions",
    "expiry",
    "cash-settlements",
    "delivery-exceptions",
    "reconciliation",
    "payments",
    "wastage",
]
TITLES = {
    "orders": "Order summary",
    "inventory": "Current inventory snapshot",
    "stock-exceptions": "Stock exceptions",
    "expiry": "Stock expiry",
    "cash-settlements": "Cash settlements",
    "delivery-exceptions": "Delivery exceptions",
    "reconciliation": "Stock reconciliation runs",
    "payments": "Payment and refund summary",
    "wastage": "Wastage and stock deductions",
}
LIMIT = 500


@router.get("/manager/stores/{store_id}/reports/{kind}/print", response_class=HTMLResponse)
async def operational_report(
    store_id: UUID,
    kind: ReportKind,
    db: Db,
    actor: Actor,
    from_date: date | None = None,
    through_date: date | None = None,
    output: Literal["print", "csv"] = "print",
) -> Response:
    permission = {
        "orders": PermissionCode.FULFILMENT_MONITOR,
        "cash-settlements": PermissionCode.DELIVERY_MONITOR,
        "delivery-exceptions": PermissionCode.DELIVERY_MONITOR,
        "payments": PermissionCode.REFUND_DECIDE,
        "wastage": PermissionCode.QUARANTINE_DECIDE,
    }.get(kind, PermissionCode.RECEIPT_REVIEW)
    await _staff(db, actor, permission, store_id)
    stores = await assigned_store_context(db, {store_id})
    if store_id not in stores:
        raise CommandProblem(404, "STORE_NOT_FOUND")
    store = stores[store_id]
    zone = ZoneInfo(store.timezone)
    generated = datetime.now(UTC)
    today = generated.astimezone(zone).date()
    start = from_date or today - timedelta(days=7)
    end = through_date or today
    if not date(2000, 1, 1) <= start <= end <= date(9998, 12, 31) or (end - start).days >= 93:
        raise CommandProblem(422, "REPORT_DATE_RANGE_INVALID")
    since = datetime.combine(start, time.min, zone)
    until = datetime.combine(end + timedelta(days=1), time.min, zone)
    if kind == "orders":
        headings, records = await order_report(db, store_id, since, until, LIMIT + 1)
    elif kind in {"cash-settlements", "delivery-exceptions"}:
        headings, records = await delivery_report(db, store_id, kind, since, until, LIMIT + 1)
    elif kind == "wastage":
        headings, records = await wastage_report(db, store_id, since, until, LIMIT + 1)
    elif kind == "payments":
        headings, records = await payment_report(db, store_id, since, until, LIMIT + 1)
    else:
        headings, records = await inventory_report(db, store_id, kind, since, until, LIMIT + 1)

    if output == "csv":

        def csv_cell(value):
            if isinstance(value, datetime):
                return value.astimezone(zone).isoformat(timespec="minutes")
            if value is None:
                return ""
            if isinstance(value, str) and (
                value.lstrip().startswith(("=", "+", "-", "@"))
                or value.startswith(("\t", "\r", "\n"))
            ):
                return "'" + value
            return value

        stream = StringIO()
        writer = csv.writer(stream)
        writer.writerow(headings)
        writer.writerows([csv_cell(value) for value in row] for row in records[:LIMIT])
        return Response(
            "\ufeff" + stream.getvalue(),
            media_type="text/csv",
            headers={
                "Cache-Control": "private, no-store",
                "Content-Disposition": f'attachment; filename="white-cloud-{kind}.csv"',
                "X-Content-Type-Options": "nosniff",
                "X-Report-Truncated": "true" if len(records) > LIMIT else "false",
            },
        )

    def cell(value: object) -> str:
        if isinstance(value, datetime):
            return escape(value.astimezone(zone).isoformat(timespec="minutes"))
        return escape(str(value)) if value is not None else "—"

    columns = "".join(f'<th scope="col">{escape(heading)}</th>' for heading in headings)
    body = "".join(
        "<tr>" + "".join(f"<td>{cell(value)}</td>" for value in row) + "</tr>"
        for row in records[:LIMIT]
    )
    note = (
        "Current authoritative balances at the generation time."
        if kind == "inventory"
        else f"{start.isoformat()} through {end.isoformat()} · {store.timezone}"
    )
    if len(records) > LIMIT:
        note += (
            " · First 500 records. Narrow the report dates to see more."
            if kind != "inventory"
            else " · First 500 SKU balances."
        )
    title = TITLES[kind]
    html = (
        '<!doctype html><html lang="en"><head><meta charset="utf-8">'
        f"<title>{escape(title)}</title>"
        "<style>body{font:14px system-ui,sans-serif;margin:2rem;color:#161946}"
        "table{width:100%;border-collapse:collapse}"
        "th,td{text-align:left;padding:.4rem;border-bottom:1px solid #bbb}"
        "thead{display:table-header-group}tr{break-inside:avoid}"
        "@media print{body{margin:0}}</style>"
        '</head><body><header><img width="180" alt="White Cloud Supermarket" '
        f'src="data:image/png;base64,{PRINT_MARK}"><h1>{escape(title)}</h1>'
        f"<p>{escape(store.name)} ({escape(store.code)})</p><p>{escape(note)}</p>"
        f"<p>Generated {generated.astimezone(zone).isoformat(timespec='minutes')}"
        f" · {escape(store.timezone)}</p></header>"
    )
    html += (
        f"<table><thead><tr>{columns}</tr></thead><tbody>{body}</tbody></table>"
        if body
        else "<p>No matching records.</p>"
    )
    return HTMLResponse(
        html + "</body></html>",
        headers={
            "Cache-Control": "private, no-store",
            "X-Content-Type-Options": "nosniff",
            "Content-Security-Policy": (
                "default-src 'none'; img-src data:; style-src 'unsafe-inline'; sandbox allow-modals"
            ),
        },
    )

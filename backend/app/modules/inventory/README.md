# inventory

Inventory owns store and lot balances, receiving and the append-only stock ledger. Migration `0006_inventory_receiving` creates the receiving schema. `POST /v1/staff/receipts` accepts an assigned Receiver's authenticated submission with `store_id`, `supplier_id`, `client_event_id`, and one or more lines with product version, bin, batch, pack MRP and quantity. Suppliers, bins and catalogue versions must exist before receiving.

The transaction creates one lot per line, records a receipt movement and audit event for each lot, and updates store/SKU balances. All received units enter blocked custody pending the authenticity and eligibility checks. Retry a timed-out submission with the same client event UUID and unchanged payload. A conflicting payload returns `409`.

Revision `0010_inventory_integrity` adds per-bin custody and causes, independent count and disposition workflows, internal bin transfers, expiry processing, and ledger reconciliation. Receipt posting initializes the first bin and its receiving custody. Authenticity releases only receiving and authenticity custody. Safety holds persist an eligibility lock and exception when allocated stock requires reconciliation.

See the [inventory implementation contract](../../../../docs/database/inventory-integrity-implementation.md) for role checks, API routes, transaction boundaries and Celery configuration. The [master ERD](../../../../docs/database/master-erd.md) and [physical dictionary](../../../../docs/database/master-data-dictionary.md) include the implemented reservation and fulfilment tables.

Revision `0012` adds order-linked FEFO reservations, bin allocation and reserved-counter reconciliation. The [commerce foundation contract](../../../../docs/database/commerce-foundation-implementation.md) documents the order coordinator and shared lock order.

Reconciliation uses outstanding pick scans, net of unpicked and dispatched units, to check picked balances at the lot and bin level. It records `PICK_CUSTODY_MISMATCH` for discrepancies and leaves the scan history and quantities available for review.

# White Cloud logical architecture

Three clients (Customer Flutter, Staff Flutter, Admin Next.js) communicate over REST/JSON with one FastAPI modular monolith. PostgreSQL is the sole authority for inventory, reservations, orders, payments, tax snapshots and audit records. Redis supports cache, rate limits and Celery queues; it is never the stock authority. Private S3-compatible object storage holds product images, label photos and verification evidence.

## MVP backend domains

Identity + Platform; Catalogue; Ingestion; Authenticity; Inventory; Orders + Cart; Assisted Orders; Payments; Fulfilment; Delivery; Delivery Pricing; Delivery Capacity; Taxation; Invoicing; Customer Support; Notifications + Audit.

Reviews & Feedback is deferred and must not be added to MVP modules, roles, APIs or migrations.

## Invariants

- `physical_on_hand = sellable_on_hand + picked_for_orders + blocked_on_hand`.
- `0 <= reserved <= sellable_on_hand`.
- `available = sellable_on_hand - reserved`.
- Inventory bucket counters, lot-level allocations and append-only movement records change in one transaction.
- Order, payment and reservation use separate state machines.
- All order/payment/receipt/adjustment writes that can be retried require idempotency.
- Clients cannot directly set order or payment statuses.
- Offline staff records are pending until server validation; they do not alter server stock.
- A receiver cannot verify their own lot; a product creator/editor cannot approve that product version.

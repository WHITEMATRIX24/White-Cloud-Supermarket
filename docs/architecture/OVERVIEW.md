# White Cloud logical architecture

Three clients (Customer Flutter, Staff Flutter, Admin Next.js) use one FastAPI modular monolith. The Flutter clients call its REST API. Admin requests pass through the Next.js authenticated gateway using the signed-in Staff identity and selected store. FastAPI owns authorization and business rules. PostgreSQL is the authority for inventory, reservations, orders, payments, tax snapshots and audit records. Redis supports cache, rate limits and Celery queues. Private S3-compatible object storage holds product images, label photos and verification evidence. [Admin integration](../clients/api-integration-guide.md)

## MVP backend domains

Identity + Platform; Catalogue; Ingestion; Authenticity; Inventory; Orders + Cart; Assisted Orders; Payments; Fulfilment; Delivery; Delivery Pricing; Delivery Capacity; Taxation; Invoicing; Customer Support; Notifications + Audit.

Reviews & Feedback is deferred and must not be added to MVP modules, roles, APIs or migrations.

## Implemented contracts

- [Master ERD](../database/master-erd.md), [physical data dictionary](../database/master-data-dictionary.md) and [domain relationships](../database/domain-relationships.md) describe the applied schema.
- [Transaction contracts](transaction-contracts.md), [state machines](state-machines.md) and [permissions](security-and-permissions.md) describe enforcement.
- The [client integration guide](../clients/api-integration-guide.md) links the three application specifications and [OpenAPI](../../contracts/openapi/v1.json).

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

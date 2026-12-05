# API contracts

Store reviewed, versioned OpenAPI snapshots here. The FastAPI application is the source of truth. Client integration begins only after endpoint request/response schemas, error formats, pagination and idempotency semantics are documented.

[`v1.json`](v1.json) snapshots the implemented API, including catalogue and inventory operations, customer checkout, hosted payment attempts, payment webhooks and refunds, and scoped assisted orders. Read the module contracts for [payments](../../backend/app/modules/payments/README.md) and [assisted orders](../../backend/app/modules/assisted_orders/README.md).

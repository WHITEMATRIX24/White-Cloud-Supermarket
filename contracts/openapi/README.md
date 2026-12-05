# API contracts

Store reviewed, versioned OpenAPI snapshots here. The FastAPI application is the source of truth. Client integration begins only after endpoint request/response schemas, error formats, pagination and idempotency semantics are documented.

[`v1.json`](v1.json) snapshots the implemented API, including catalogue and inventory operations, customer checkout, payment and refunds, call-desk orders, fulfilment, delivery proof, returns, and cash settlement. Read the module contracts for [payments](../../backend/app/modules/payments/README.md), [assisted orders](../../backend/app/modules/assisted_orders/README.md), [fulfilment](../../backend/app/modules/fulfilment/README.md), and [delivery](../../backend/app/modules/delivery/README.md).

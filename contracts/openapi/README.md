# API contracts

Store reviewed, versioned OpenAPI snapshots here. The FastAPI application is the source of truth. Client integration begins only after endpoint request/response schemas, error formats, pagination and idempotency semantics are documented.

[`v1.json`](v1.json) snapshots the implemented API, including catalogue and inventory operations, customer checkout, payment and refunds, call-desk orders, fulfilment, delivery proof, returns, cash settlement, support, invoices, media and notifications. Read the module contracts for [payments](../../backend/app/modules/payments/README.md), [assisted orders](../../backend/app/modules/assisted_orders/README.md), [fulfilment](../../backend/app/modules/fulfilment/README.md), [delivery](../../backend/app/modules/delivery/README.md), [support](../../backend/app/modules/customer_support/README.md), [invoicing](../../backend/app/modules/invoicing/README.md), and [notifications](../../backend/app/modules/notifications/README.md).

Run `python scripts/check_openapi.py ../contracts/openapi/v1.json` from the backend directory with its development dependencies installed. The check compares decoded schema objects with FastAPI and emits a diff on drift. See the [client integration guide](../../docs/clients/api-integration-guide.md) for authorization and workflow details.

# White Cloud Supermarket — Phase 2 implementation contracts

**Stage** — Working design baseline. The running FastAPI OpenAPI document is authoritative for implemented routes.

## Master domain and migration map

```mermaid
flowchart LR
    PLATFORM[Platform and store coverage] --> IDENTITY[Identity and store roles]
    IDENTITY --> AUDIT[Audit and actor history]
    PLATFORM --> CATALOGUE[Catalogue and publication]
    IDENTITY --> CATALOGUE
    TAX[Tax classifications] --> CATALOGUE
    CATALOGUE --> INGESTION[Product intake and evidence]
    INGESTION --> AUTHENTICITY[Product and lot decisions]
    CATALOGUE --> INVENTORY[Lots and stock ledger]
    PLATFORM --> PRICING[Delivery pricing and capacity]
    CATALOGUE --> ORDERS[Carts, quotes and orders]
    TAX --> ORDERS
    PRICING --> ORDERS
    ORDERS --> RESERVATIONS[Stock reservations]
    INVENTORY --> RESERVATIONS
    ORDERS --> ASSISTED[Assisted phone sessions]
    ORDERS --> PAYMENTS[Payments and refunds]
    RESERVATIONS --> FULFILMENT[Picking and packing]
    FULFILMENT --> DELIVERY[Attempts, proof and returns]
    PAYMENTS --> DELIVERY
    DELIVERY --> SUPPORT[Support and resolution]
    PAYMENTS --> INVOICES[Invoices and credit notes]
    TAX --> INVOICES
    AUDIT --> OUTBOX[Notifications and outbox consumers]
```

Arrows describe schema and design prerequisites. Domain effects can flow in both directions through services. For example, a lot decision points to a lot, and a lot hold calls Inventory to reconcile allocations. Use explicit service orchestration within the caller’s transaction for cross-domain state changes.

| Package | Owned records and implementation state |
|---|---|
| [Identity and Platform](../database/identity-platform-erd.md) | Revisions `0001`–`0003` implement stores, postcode coverage, roles and staff sessions. `0007` adds customer profiles and OTP challenges, with live delivery awaiting an SMS provider. [Revision `0011_delivery_foundation`](../database/delivery-foundation-implementation.md) adds owned addresses, operating schedules, exceptional closures and operational serviceability. |
| Audit and Notifications | Revision `0004` implements append-only audit. Outbox leasing and notification delivery are designed in [Commerce and Operations](../database/commerce-operations-erd.md). |
| [Catalogue, Ingestion and Authenticity](../database/catalogue-ingestion-authenticity-erd.md) | Revision `0005` implements SKU identity, versions, barcode mappings and suppliers. [Revision `0008`](../database/catalogue-publication-implementation.md) adds approval, authenticity, evidence and publication. [Revision `0009`](../database/product-ingestion-implementation.md) adds provider lookup, draft capture and confirmation, and durable version submission. |
| [Inventory and Reservations](../database/inventory-reservations-erd.md) | Revision `0006` implements receipts, lots and the stock ledger. Revision `0008` adds release and holds. Revision `0009` tracks supplier references and legacy blocked causes. [Revision `0010`](../database/inventory-integrity-implementation.md) adds bin custody, counts, adjustments, expiry and reconciliation. [Revision `0012`](../database/commerce-foundation-implementation.md) adds order-linked stock allocations and reserved-counter reconciliation. |
| [Commerce and Operations](../database/commerce-operations-erd.md) | [Revision `0011`](../database/delivery-foundation-implementation.md) adds delivery tax profiles, fee rules, capacity policies and windows. [Revision `0012_commerce_foundation`](../database/commerce-foundation-implementation.md) adds carts, reviewed tax inputs, immutable quotes, gated checkout and capacity allocations. Payment integration and fulfilment remain planned. |

### Physical schema and migration rules

- Use UUID primary keys for transactional entities, stable text codes for fixed policy lookups, PostgreSQL `TIMESTAMPTZ` for events, and a store timezone for local operating times. Store calendar dates printed on packaging separately from derived expiry instants.
- Use integer units for counted stock and integer paise for monetary amounts. Preserve exact decimal tax rates and package quantities with an explicit unit. Add CHECK constraints for nonnegative balances, price bounds within a row, valid state values, and event lifetimes. Validate related-row inequalities under transaction locks.
- Use scoped foreign keys for version, SKU, store and order pairing when those references travel together. Use restrictive deletion for referenced history. Immutable versions, movements, accepted quotes/snapshots and issued documents get corrections through linked records.
- Index normalized barcode, exact customer phone, store/SKU, lot expiry, reservation deadline, order/store/status, and provider references. Use partial unique indexes for active barcode ownership, active role/store assignments, live reservations and active delivery attempts. Prevent date-range overlap for effective price, fee and tax rules at their natural business scope.
- Run every new revision from a clean PostgreSQL schema and from its predecessor. Check model drift and test intended downgrades on isolated data. Seed stable roles and policy keys. Keep staff, rates, stock and store operations data environment-managed.

## API contracts

Clients use the server’s selected store and role context. API requests carry a server-issued bearer credential where needed. Published version identifiers, resource-owner IDs and scope checks come from backend records. Staff devices cannot set a status by sending a new state value; dedicated commands enforce transitions and their guards.

| Surface | Request and authoritative result | Authorization and status |
|---|---|---|
| `GET /v1/serviceability` | `postal_code` → `serviceable`, `store_id`, `service_area_id`. | Public geographic check. Invalid syntax `422`. Implemented. |
| [Addresses and delivery estimate](../database/delivery-foundation-implementation.md#api-contract) | Owned addresses and advisory estimates with current fee/tax inputs and earliest available workload window. Public postcode checks can opt into operating and capacity status. | Customer ownership and optional public postcode coverage. Super Admin configuration and scoped Manager reads require MFA. Implemented. |
| `POST /v1/staff/auth/login`, `/refresh`, `/logout`; `GET /v1/staff/auth/me` | Credential or bearer requests return session tokens, or identity plus role/store context. | Staff identity; Manager/Super Admin require MFA. Implemented. |
| `POST /v1/customer/auth/otp`, `/otp/confirm`, `/refresh`, `/logout`; `GET /v1/customer/auth/me` | Normalized phone and challenge/code; return a customer session after atomic verification. | Public rate-limited challenge and customer-scoped bearer sessions. Implemented with a test sender; live SMS is unconfigured. |
| `GET /v1/catalogue`, `GET /v1/catalogue/products/{sku_id}` | Resolved `store_id` and a SKU cursor for the list; return only eligible listings with approved label fields, price and available stock. | Public catalogue. Implemented. |
| `POST /v1/staff/receipts` | Client event ID, store, supplier and receiving lines. Returns receipt and lot IDs after posting in blocked custody. | Assigned Receiver only. Implemented. |
| [Barcode lookup, ingestion drafts, extraction and sync](../database/product-ingestion-implementation.md#route-contract) | Store-scoped lookups, revisioned capture, attached evidence, confirmed fields and durable review handoff. | Scoped staff capture, Receiver confirmation and submission, Manager review. Implemented. |
| [Inventory integrity APIs](../database/inventory-integrity-implementation.md#api-contract) | Store/SKU, lot/bin and expiry reads, revisioned physical counts, reviewed corrections, damage/disposal, bin moves and reconciliation reports. | Assigned Receivers capture observations and requests. Store-scoped Manager or Super Admin reviews with MFA and maker-checker checks. Implemented. |
| [Catalogue review, lot decisions, listing prices and evidence](../database/catalogue-publication-implementation.md#publication-and-apis) | Exact version, evidence, reason and expected prior decision or revision. Commands return decision, listing or price IDs. Holds affecting reserved or picked stock persist an eligibility lock and exception and return a reconciliation conflict. | Scoped Manager or Super Admin with maker-checker checks. Evidence upload has its own scope. Implemented. |
| [Cart, quote and order APIs](../database/commerce-foundation-implementation.md#api-surface) | Owned carts and advisory quotes. Placement revalidates the quote and atomically holds stock and workload. Expiry and pending cancellation release both. | Owner-only access and local/test gate for placement. Manager exceptions and workload views require MFA and store scope. Implemented. |
| `POST /v1/staff/assisted/customers/lookup`, `/v1/staff/assisted/sessions`, `PUT /v1/staff/assisted/sessions/{id}/cart`, `POST /v1/staff/assisted/sessions/{id}/orders` | Exact phone in request body; return minimized result. Identity check and consent bind a limited session for cart entry and an audited order. | Assigned Call-desk Agent or explicitly allowed Super Admin. Audited and rate-limited. Planned. |
| `POST /v1/orders/{id}/payment-attempts`, `POST /v1/payments/webhooks/{provider}` | Create/return hosted session within the hold. Webhook verifies original bytes, provider scope, event identity, amount and currency. | Owner or permitted staff; authenticated provider for callbacks. Planned. |
| `GET /v1/staff/pick-tasks`, `POST /v1/staff/pick-tasks/{id}/scan`, `/short-pick`, `POST /v1/staff/pack-records`, `POST /v1/staff/unpick-tasks/{id}/scan` | Product, lot, bin and bag scans against current task revision. Respond with server-committed quantities and line outcome. | Assigned store and task. Online authoritative commit. Planned. |
| `GET /v1/staff/delivery-tasks`; `POST /v1/staff/delivery-tasks/{id}/dispatch`, `/collect-cash`, `/upi-at-door`, `/complete`, `/delivery-failed` | Assigned attempt and scans, exact amount or verified provider link, and one delivery OTP after settlement. Return current custody and collection outcome. | Assigned Rider; Manager authorizes exceptions and reattempts. Planned. |
| `POST /v1/support/cases`, `GET /v1/manager/support/cases`, `POST /v1/manager/refunds` | Case, order and relevant lines, reason and evidence. Report refund intent separately from confirmed money movement. | Customer owns case; Manager within policy and Super Admin for escalation. Planned. |
| `POST /v1/admin/stores`, `/v1/admin/users`, `PUT /v1/admin/users/{id}/roles`, `/v1/admin/delivery-fees`, `/v1/admin/capacity-policies` | Configuration commands with validated store scope, actor, request correlation and expected current revision. | MFA-verified Super Admin. Planned. |

### Request and error conventions

- Require a client-generated idempotency key for retriable business writes. Scope it to operation and authorized actor/store. Persist a canonical request fingerprint and result in the business transaction. Return original success on identical replay; return `409 IDEMPOTENCY_CONFLICT` for a changed request.
- Return `401` for missing/invalid session, `403` for forbidden role or scope, and `404` when exposing a protected identifier would leak another account’s resource. Return `422 VALIDATION_ERROR` for invalid fields. Never echo credentials, OTPs, webhook secrets or sensitive identifiers in error details.
- Use `409 REVISION_CONFLICT`, `ORDER_TRANSITION_FORBIDDEN`, `STOCK_UNAVAILABLE`, `CAPACITY_UNAVAILABLE` or `PRICE_CHANGED` for guarded state conflicts. Include only safe retry information such as a current revision or the next eligible estimate. Use `429` with retry guidance for throttled actions and `503` for a required provider that is unavailable.
- Capture durable events before external calls. Provider retries reuse the original provider idempotency key. Clients retry with the same key only for idempotent business commands. Refresh-token rotation is intentionally single-use and replay revokes the session.

## Client screens and state

| Client | MVP navigation and authoritative states |
|---|---|
| Customer Flutter | OTP and address selection → delivery coverage → catalogue and label detail → cart → quote and hosted payment → order tracking, invoice and support. Address changes invalidate dependent store results. Handle unavailable, reprice, full capacity, expired hold, pending payment, late success and cancellation explicitly. |
| Staff Flutter | Staff sign-in and MFA where required → authorized store/role selection. Receiver mode provides scan/manual fallback, label capture and a queue with local draft, uploading, accepted and conflict states. Picker mode guides task claim, SKU/lot scan, short pick, bag labels and unpick. Rider mode shows the assigned attempt, scan/dispatch, collection, proof and failure. Call-desk mode provides exact lookup, consent, cart read-back and order entry. |
| Admin Next.js | MFA session gate and assigned-store selection → review queues and maker-checker decisions, stock/expiry/count exceptions, order and capacity board, support/refunds and rider settlements. Super Admin can configure platform policies, review escalations and audit privileged actions. |

Use generated clients for server DTOs. Flutter presentation uses explicit loading, ready, pending sync, conflict and terminal states. Admin queries distinguish empty results from permission and stale-data failures. Device state is a cache of server decisions. Offline permissions allow only configured capture operations, and conflicts require review before stock changes.

## Remaining Phase 2 acceptance evidence

- Review the draft entity packages and physical constraints against launch policy, then implement the remaining linked models, migrations and test data in dependency order.
- Publish and validate machine-readable OpenAPI for the remaining operations. The proposed endpoint matrix is the input to that work.
- Connect the three client starters to the agreed screens and states, with role isolation, error and offline reconciliation tests as appropriate.
- Run database concurrency and lifecycle tests for the inventory, reservation, capacity, payment and dispatch invariants before marking Phase 2 complete.

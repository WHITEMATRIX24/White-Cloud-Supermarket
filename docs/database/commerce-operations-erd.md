# White Cloud Supermarket — Commerce and Operations ERD

**Design stage** — Phase 2.2 · Draft 0.1

**Baseline** — Workflow v2 sections 9–21. This package depends on [Identity and Platform](identity-platform-erd.md), [Catalogue, Ingestion and Authenticity](catalogue-ingestion-authenticity-erd.md), and [Inventory and Reservations](inventory-reservations-erd.md).

[Revision `0012_commerce_foundation`](commerce-foundation-implementation.md) implements carts, reviewed tax contexts, immutable checkout quotes and orders, and atomic stock and capacity holds. Placement is gated to explicitly enabled local/test environments. Pending cancellation, expiry and shortage handling run through the order coordinator. Subsequent sections describe the planned payment, assisted order and fulfilment integration.

## Checkout, assisted ordering and capacity

```mermaid
erDiagram
    CUSTOMER_PROFILES ||--o{ CARTS : owns
    CUSTOMER_PROFILES ||--o{ ASSISTED_SESSIONS : authorizes
    USERS ||--o{ ASSISTED_SESSIONS : operates
    ASSISTED_SESSIONS o|--o| CARTS : edits
    CUSTOMER_ADDRESSES ||--o{ CARTS : selected_for
    CARTS ||--o{ CART_ITEMS : contains
    SKUS ||--o{ CART_ITEMS : selects
    CARTS ||--o{ CHECKOUT_QUOTES : reprices
    CHECKOUT_QUOTES ||--o| ORDERS : converts
    ORDERS ||--|{ ORDER_ITEMS : snapshots
    ORDERS ||--o{ ORDER_STATE_HISTORY : records
    ORDERS ||--o{ ORDER_EXCEPTIONS : reports
    STORE_SERVICE_AREAS ||--o{ DELIVERY_FEE_RULES : versions
    DELIVERY_FEE_RULES ||--o{ CHECKOUT_QUOTES : prices
    TAX_CLASSIFICATIONS ||--o{ DELIVERY_TAX_PROFILES : classifies
    DELIVERY_TAX_PROFILES ||--o{ DELIVERY_FEE_RULES : prices
    STORES ||--o{ CAPACITY_POLICIES : configures
    CAPACITY_POLICIES ||--o{ CAPACITY_WINDOWS : schedules
    CAPACITY_WINDOWS ||--o{ CAPACITY_ALLOCATIONS : assigns
    ORDERS ||--o{ CAPACITY_ALLOCATIONS : reserves
    ORDERS ||--o{ RESERVATIONS : allocates_stock
```

| Owner and entities | Primary facts and constraints |
|---|---|
| Orders · `carts`, `cart_items` | Customer-owned address, serving store, mutable revision, SKU and positive quantity. Unique line per cart/SKU. Store change revalidates every item. |
| Assisted Orders · `assisted_sessions` | One customer, staff actor, store, external call reference, identity check result, consent and read-back times, expiry, and status. Staff can act only within that session and configured limits. Store no customer access token. Address changes require the configured additional check. |
| Orders · `checkout_quotes` | Immutable server quote with cart and address revisions, protected address reference, store and area, fee and product price versions, line and tax snapshots, estimated workload window, totals and expiry. Convert at most once when its owner accepts the current quote. |
| Orders · `orders`, `order_items` | Order ID, customer, store and area, app channel, quote, status and deadlines. Orders store the original destination and contact as JSON. Items pin SKU, product and label version, quantity, MRP, price and tax facts. |
| Orders · `order_state_history`, `order_exceptions` | Append-only state transitions and shortages. Transitions carry the prior and new state, reason, actor or job correlation, and unique order revision. |
| Delivery Pricing · `delivery_fee_rules` | Store/service-area mapping, immutable rule version, active period, fixed paise and tax profile. Prevent overlapping effective periods for an enabled mapping. Snapshot fee and tax treatment on checkout/order. Super Admin may configure. |
| Delivery Capacity · `capacity_policies`, `capacity_windows` | Effective store policy, non-overlapping window bounds, immutable capacity limits, and held, committed and consumed workload. Revision `0011` implements advisory estimates and generation. |
| Delivery Capacity · `capacity_allocations` | Actual order and same-store window FKs, workload quantities, state and release history. At most one current allocation per order. Current checkout implements held and released capacity. |

Only the server selects the serving store and earliest available capacity window. A quote is a priced proposal. Order creation uses the accepted quote or returns a reprice result, then creates the stock reservation and capacity allocation atomically. The accepted quote response must communicate the hold expiry. The app and phone flows share the same services. Accepted phone pay-at-door orders begin `CONFIRMED`, with FIRM stock, committed capacity and payment `COLLECTION_DUE`.

Capacity transitions from `HELD` to `COMMITTED` when the order confirms and from `COMMITTED` to `CONSUMED` when picking begins. Cancellation or expiry can release HELD capacity. COMMITTED capacity may be released before window closure and before work begins. CONSUMED remains in historical workload. Increment and decrement the appropriate order and item counters in the same locked transaction. Preserve the window policy version for later reconciliation.

## Payments, collections and settlement

```mermaid
erDiagram
    ORDERS ||--|| PAYMENTS : settles
    PAYMENTS ||--o{ PAYMENT_ATTEMPTS : retries
    PAYMENT_ATTEMPTS o|--o{ WEBHOOK_EVENTS : matches
    PAYMENT_ATTEMPTS ||--o{ PAYMENT_CAPTURES : confirms
    PAYMENTS ||--o{ COLLECTION_ATTEMPTS : collects_at_door
    DELIVERY_ATTEMPTS ||--o{ COLLECTION_ATTEMPTS : takes_payment
    COLLECTION_ATTEMPTS ||--o| CASH_COLLECTIONS : receives_cash
    CASH_SETTLEMENTS o|--o{ CASH_COLLECTIONS : reconciles
    PAYMENTS ||--o{ REFUNDS : refunds
    PAYMENT_CAPTURES o|--o{ REFUNDS : reverses
    CASH_COLLECTIONS o|--o{ REFUNDS : repays
    REFUNDS ||--o{ REFUND_LINES : itemizes
    ORDER_ITEMS o|--o{ REFUND_LINES : attributes
    REFUNDS ||--o{ REFUND_ATTEMPTS : settles
```

| Entity | Primary facts and constraints |
|---|---|
| `payments`, `payment_attempts` | Payment aggregate and currency, amount due, method, state and active reference. Attempt number unique per payment, with method, provider account/order reference, expiry and outcome. Keep original amounts and provider mappings for retries and late captures. |
| `webhook_events`, `payment_captures` | Unique `(provider, provider_account, provider_event_id)` for verified inbound events. Capture ID unique in its provider scope. Store amount/currency, mapped attempt, verification result, payload digest and processing outcome. Verify signature and mapping before changing business state. Duplicate events acknowledge the prior result; duplicate captures are reconciled separately and refunded. |
| `collection_attempts`, `cash_collections` | Link method and amount to order, assigned delivery attempt and actor. Cash requires exact amount and a receipt reference; one accepted cash collection per order. UPI uses a provider reference and dynamic QR for that amount. Changing the amount retires the old QR; a late capture on it follows reconciliation. |
| `cash_settlements` | Store, rider, shift or day, collection references, expected and received totals, variance reason, verifier and timestamps. Each cash collection belongs to at most one settlement. Keep UPI in gateway reconciliation. |
| `refunds`, `refund_lines`, `refund_attempts` | Order/payment, original capture or cash collection, reason, approval actor, one durable intent per idempotency key, amount in paise and state. A refund line points to an order item or a fee component. Attempt tracks provider or approved manual settlement evidence. Allow one refund in flight per payment, queue other intents, and cap confirmed plus pending amounts against each captured or collected amount. |

Payments owns its state independently of the order and reservation. A single failed attempt leaves the order eligible for a retry while the reservation is live. A terminal failure releases stock and capacity through Orders. Verified late captures may confirm only when all remaining stock and capacity are acquired within the grace period. On failure, close the order and create the full refund intent in the same transaction. Provider refund requests run from durable commands after commit. A cancelled order stays cancelled while a later capture is reconciled and refunded.

## Fulfilment, delivery and support

```mermaid
erDiagram
    ORDERS ||--o{ PICK_TASKS : queues
    PICK_TASKS ||--|{ PICK_LINES : presents
    ORDER_ITEMS ||--o{ PICK_LINES : fulfils
    ORDERS ||--o{ BAGS : packs
    BAGS ||--o{ PICKED_UNITS : contains
    ORDERS ||--o{ UNPICK_TASKS : reworks
    PICKED_UNITS ||--o{ UNPICK_TASKS : returns
    ORDERS ||--o{ DELIVERY_TASKS : assigns
    DELIVERY_TASKS ||--|{ DELIVERY_ATTEMPTS : executes
    DELIVERY_ATTEMPTS ||--o{ DELIVERY_BAG_SCANS : verifies
    BAGS ||--o{ DELIVERY_BAG_SCANS : scans
    DELIVERY_ATTEMPTS ||--o| DELIVERY_PROOFS : completes
    DELIVERY_ATTEMPTS ||--o{ RETURNS : returns
    RETURNS ||--|{ RETURN_ITEMS : reconciles
    PICKED_UNITS ||--o{ RETURN_ITEMS : traces
    CUSTOMER_PROFILES ||--o{ SUPPORT_CASES : opens
    ORDERS o|--o{ SUPPORT_CASES : concerns
    SUPPORT_CASES ||--o{ SUPPORT_CASE_EVENTS : records
    SUPPORT_CASES o|--o{ REFUNDS : requests
```

| Owner and entities | Primary facts and constraints |
|---|---|
| Fulfilment · `pick_tasks`, `pick_lines` | Order/store, assignee and task status; order item, planned/picked/short quantities, exception links and resolved time. Picking consumes existing allocations using the Inventory service. Store claim and expected version prevent parallel claims. |
| Fulfilment · `bags`, `unpick_tasks` | Unique bag QR, order, sealing actor/time, contents and void or replacement reference. Unpick targets a picked group and an eligible bin or blocked destination. Scope each movement by source scan key; hold-induced accounting may precede physical segregation. |
| Delivery · `delivery_tasks`, `delivery_attempts`, `delivery_bag_scans` | Order/store, assigned rider, bounded attempt number, state and dates. Unique attempt per order/number and one active attempt. Deduplicate dispatch bag scans. A reattempt retains prior custody history and creates a new proof challenge. |
| Delivery · `delivery_proofs` | One challenge per delivery attempt, keyed digest, expiry, attempt count, consumed time, proof actor and payment reference. Only accept after PAID. Record a paid-without-proof exception for Manager resolution, preserving collection and custody state. |
| Delivery and Inventory · `returns`, `return_items` | Delivery owns the return and dispatch-item reconciliation. Inventory records blocked custody and disposition. Prevent returned quantity exceeding dispatched quantity. Close failed delivery only after inventory, payment and support decisions finish. |
| Customer Support · `support_cases`, `support_case_events` | Customer/store, optional order, category, assignee, state, reason, evidence references, proposed remedy, closure and optional prior case. Append status or evidence events. Store Manager resolves within policy; Super Admin handles escalations and excess refund amounts. |

Order transitions follow Workflow v2 sections 9 and 14–15. Packing requires every line resolved, at least one picked unit and valid bags. Cancellation after picking pauses work and creates unpick tasks on approval. Pre-dispatch recalls invalidate affected bags and move residual orders back to picking. Delivery completion requires both settled payment and the current attempt’s proof. A case follows `OPEN → UNDER_REVIEW`, with customer clarification or proposed resolution before `RESOLVED → CLOSED`. Closure can be followed by a new linked case.

## Tax, invoicing and durable notifications

```mermaid
erDiagram
    LEGAL_ENTITIES ||--o{ SELLER_TAX_REGISTRATIONS : registers
    TAX_CLASSIFICATIONS ||--o{ TAX_PROFILE_VERSIONS : versions
    SELLER_TAX_REGISTRATIONS ||--o{ ORDER_TAX_CONTEXTS : settles
    ORDERS ||--|| ORDER_TAX_CONTEXTS : snapshots
    ORDER_TAX_CONTEXTS ||--|{ ORDER_TAX_SNAPSHOTS : calculates
    ORDER_ITEMS o|--o{ ORDER_TAX_SNAPSHOTS : itemizes
    INVOICE_SERIES ||--o{ INVOICES : numbers
    ORDERS ||--o{ INVOICES : documents
    INVOICES ||--|{ INVOICE_LINES : lists
    INVOICES ||--o{ CREDIT_NOTES : credits
    CREDIT_NOTES ||--|{ CREDIT_NOTE_LINES : lists
    REFUNDS o|--o{ CREDIT_NOTES : settles
    OUTBOX_EVENTS ||--o{ NOTIFICATION_DELIVERIES : triggers
```

| Owner and entities | Primary facts and constraints |
|---|---|
| Taxation · `seller_tax_registrations`, `tax_classifications`, `tax_profile_versions` | Legal entity, jurisdiction, registration and effective period. Product or delivery-fee classification with adviser-approved tax components, prices-inclusive basis and configuration version. Represent money in integer paise and rates as exact decimals. |
| Taxation · `order_tax_contexts`, `order_tax_snapshots` | Seller, bill-to/ship-to and jurisdiction inputs, calculation version, HSN/classification, line or fee component, quantity, unit price, taxable amount, rates, component amounts and rounding. Immutable snapshots supply invoice and refund math. Store revised fulfilled-quantity calculations as separate records referencing original inputs. |
| Invoicing · `invoice_series`, `invoices`, `invoice_lines` | Registration and financial-year series, locked next number and uniqueness across issued documents. Immutable issued invoice, legal and recipient snapshots, order, settlement context and rounded totals. Final issue event and legal fields depend on sign-off. |
| Invoicing · `credit_notes`, `credit_note_lines` | Separate numbered document referencing the issued invoice, affected lines, reason, exact component amounts and applicable refund or settlement. The original invoice remains intact. |
| Notifications · `outbox_events`, `notification_deliveries` | Insert event in the same transaction as originating business change; unique source event and effect. Dispatcher leases pending work and retries using stable provider idempotency keys. Store channel, template version and delivery outcome. Minimize recipient data and reference private content through controlled storage. |
| Audit · `audit_events` | Implemented append-only audit table. Associate actor, subject, outcome, request and store. Each domain supplies safe structured facts for approvals, pricing, stock, payment, delivery and support decisions. Persist the event in the business transaction. |

### Policy inputs still needed

- Set store-level capacity limits, preparation and delivery buffers, and the confirmed-to-picking SLA.
- Confirm accepted cash custody procedure when OTP proof fails, reattempt limits and return disposition. In the interim design the financial collection remains recorded and a Manager exception remains open.
- Confirm the provider choice, webhook event mapping and reconciliation capabilities before enabling actual payments.
- Obtain the project’s tax and invoice policy inputs and launch declaration rules. Schema and contracts hold versioned slots for these inputs and fail closed at execution when a required policy is absent.

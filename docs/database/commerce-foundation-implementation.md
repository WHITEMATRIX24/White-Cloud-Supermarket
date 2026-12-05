# Commerce, checkout and reservations

Revision `0012_commerce_foundation` depends on `0011_delivery_foundation` and uses the existing catalogue, identity, delivery, and stock tables. Checkout order placement requires `COMMERCE_CHECKOUT_ENABLED=true` and `APP_ENV` set to `local` or `test`. The gate defaults off. Carts and quotes are advisory. The payments, assisted-ordering, picking, packing, and delivery execution boundaries remain planned.

## Physical data dictionary

| Tables | Scope and invariants |
|---|---|
| `carts`, `cart_items` | Customer-owned address FK, selected store, lifecycle state and revision. At most one active cart per customer. Each cart/SKU pair is unique. Lines store positive integer units and the last advisory unit price. |
| `checkout_quotes` | Owned cart and address references with captured revisions, mapped store and service area, policy and window, expiry, totals and an append-only line and tax snapshot. |
| `orders`, `order_items` | An accepted quote produces one order with a public reference, channel, state revision, reservation deadline, grace deadline, and address and tax snapshots. Line FKs pin the approved product, label and price versions. Item counters record ordered, cancelled and fulfilled units. |
| `order_state_history`, `order_exceptions` | Append-only transitions and exceptions, with actor or worker correlation. Exceptions identify the affected order and resource and can record a confirmed line's exact shortage. |
| `reservations`, `reservation_lines`, `reservation_allocations` | Unique order/generation with one current generation. Scoped line and allocation FKs pin the order item, store, SKU, lot/bin and product version. Remaining units equal allocated minus released minus picked. Terminal generations and the original allocation identities are immutable. |
| `capacity_allocations` | Actual order and same-store capacity window FKs, order count and item workload, and one current row per order. Released rows retain their original window and workload. |
| `product_tax_profiles`, `store_tax_contexts` | Append-only, non-overlapping effective versions. Product tax profiles refer to existing classifications and hold reviewed HSN, rate components and price basis. Store contexts hold seller registration reference, origin, approved postcode-to-state mapping, and the reviewed delivery component split. |

Existing addresses, lots and capacity windows gain scoped unique keys for these foreign keys. Existing editions of inventory and price records are preserved. The downgrade guard protects persisted order and reservation history.

## Carts, quotes and tax

Cart commands use expected revisions and UUID idempotency keys. An address selection that changes the store checks every existing line before committing. A failed revalidation leaves the current address and quantities intact. The cart shows available quantities and advisory price changes. The foundation permits 50 lines and 99 units per SKU. Address edits and cart changes invalidate previously quoted revisions.

A quote is valid for five minutes by default and reads live catalogue versions, labelled MRPs, the established order price, the effective fee, reviewed tax inputs, and the earliest capacity window that can cover the payment hold. The quote stores the protected address reference and its revision. The accepted order stores an independent copy of the destination and contact information.

Tax uses configured integer basis points with per-line half-up rounding. The tax on a tax-inclusive sticker amount is `round(sticker × rate / (10000 + rate))`. For an exclusive amount it is `round(sticker × rate / 10000)`. Round the configured central share of intra-state line tax half-up and assign the residual to the state component. The inter-state component receives the full rounded tax for that line. Delivery uses its own configured profile and the store’s reviewed split. The customer’s address state must match the reviewed mapping for its postal code. The final merchandise line total must fit printed MRP. Totals show the tax included in prices and any tax added. A changed input requires a new quote and acceptance.

No rate or place-of-supply treatment is inferred from an address label. A reviewed seller context, product profiles, and delivery fee and tax profiles are required. The calculation covers configured GST components within this foundation. Any additional statutory treatment, cess, filing rules, invoicing and credit notes require review and implementation before launch.

## Transaction and lock order

Checkout authorizes the owner, claims the UUID command key and serializes the customer’s address and cart. It then locks the store operating row, creates the order identity, locks or materializes the quoted capacity window, and locks SKU rows in sorted order. Stock writes use the existing store/SKU summary, lot, bin and custody locks. The store mutex uses PostgreSQL `FOR NO KEY UPDATE` so warehouse writes can take foreign-key key-share locks while holding a SKU. Existing safety commands commit their eligibility fence under the existing inventory locks before the order coordinator runs.

Under those locks, checkout compares the active store coverage, current prices, tax inputs and exact product/label versions with the accepted quote. It excludes blocked portions and ineligible bins, rechecks shelf life at the workload window, and reserves through the existing FEFO query. Expiry comes first, optional missing expiry comes last, and ties use stable lot and bin IDs. The established ledger and movement-detail tables retain reserved-counter deltas and before/after balances. Physical and sellable counts remain governed by Inventory’s custody equation.

The stock claims, order and workload holds, snapshots, audit, transition history and idempotency response commit together. A failure rolls back the order, its holds and any window materialized by checkout. Reconciliation compares each bin’s reserved counter with live allocations and compares held, committed and consumed counters in both capacity dimensions with actual order-linked allocations. Reports preserve the counters for investigation.

## States and safety processing

| Aggregate | Implemented behavior |
|---|---|
| Order | Place as `PENDING_PAYMENT`. An explicit cancellation or an unfulfillable pending safety hold moves it to `CANCELLED`. A missed hold deadline moves it to `PAYMENT_EXPIRED`, releases both holds, and starts a bounded late-payment interval. The sweeper closes the interval with `CANCELLED`. |
| Reservation | `ACTIVE → RELEASED` for cancelled pending work, or `ACTIVE → EXPIRED` at the hold deadline. Future verified payment owns `FIRM` and any new reservation generation. Future fulfilment owns `CLOSED`. |
| Capacity allocation | `HELD → RELEASED` for expiry, cancellation or replacement. The former window remains in history. Future verified payment and picking own `COMMITTED` and `CONSUMED`. |

The default hold is ten minutes and the late-payment interval is five minutes. Retries use the original deadline. The future verified-payment coordinator must recheck the order state, affected lots, exceptions, closures and capacity under the same lock order before confirming. The complete future order state vocabulary is `CONFIRMED`, `PICKING`, `PACKED`, `CANCEL_REQUESTED`, `OUT_FOR_DELIVERY`, `DELIVERED`, `DELIVERY_FAILED`, `RETURN_RECEIVED`, and `CLOSED_FAILED` alongside the states implemented here.

Celery Beat dispatches `commerce.sweep` every 60 seconds by default. It runs even when order placement is disabled. Existing quarantine and expiry fences protect new stock claims immediately. Closures prevent new allocation into affected windows under the store operating lock. The sweeper locks the store, affected order and capacity window before SKU and custody work. It checks FIRM orders first by confirmation time and follows with pending orders by creation time and stable ID. Replacement keeps the original approved version, label and MRP. A pending order with incomplete stock replacement is cancelled and its other stock and capacity holds are released. A confirmed shortage records the affected order line and missing units and sets a durable safety block.

For a pending order affected by a store closure, the worker can move workload to a later eligible window at the same store within the current estimate horizon. It rechecks the shelf-life effect on all held stock, preserves history, and retains the accepted quote amount. Customer order detail shows the current assigned window alongside the accepted window. When replacement cannot proceed, pending work is cancelled and confirmed work is blocked for review. If counters or state prevent a safe operation, the service writes a durable order safety block and exception for investigation.

## API surface

| Prefix | Operations |
|---|---|
| `/v1/cart` | Get or create an owned cart, add or remove lines, revise quantity and select an address. |
| `/v1/checkout/quote` | Create and read owned time-limited quotes. |
| `/v1/orders` | Gated placement, owner-only history and detail, and pending cancellation. |
| `/v1/manager/stores/{store_id}` | Scoped order, exception and capacity allocation monitoring. |
| `/v1/admin` | Append reviewed product tax profiles and store tax contexts. |

Customer order reads use private no-store responses. Manager monitoring uses existing MFA-protected fulfilment and delivery permissions. Tax configuration uses the existing Super Admin platform-rules permission. Address fields remain out of audit facts and the order-placement replay payload. Clients that replay a placement key receive the original committed response and can fetch current order state separately.

# orders

Orders owns carts, immutable checkout quotes and order snapshots, state history, and the checkout transaction across inventory and delivery capacity. Placement defaults off and requires a local or test environment. The order coordinator handles pending cancellation, expiry and safety shortages.

See the [commerce foundation contract](../../../../docs/database/commerce-foundation-implementation.md) for the APIs, state guards and lock order.

### Customer checkout persistence and COD

APP carts remain ACTIVE while an online order awaits payment; the cart view exposes pending_order_id and editing/duplicate checkout are blocked during the payment and late-capture window. Confirmed purchase marks the matching cart CHECKED_OUT. Cancellation or final expiry unlocks the same cart without deleting items. PHONE checkout remains unchanged. Quotes advertise PAY_AT_DOOR only for explicitly enabled customer stores and within the configured maximum; the server rechecks on placement and uses the existing collection-due, stock and capacity confirmation workflow. Local/test only.

# orders

Orders owns carts, immutable checkout quotes and order snapshots, state history, and the checkout transaction across inventory and delivery capacity. Placement defaults off and requires a local or test environment. The order coordinator handles pending cancellation, expiry and safety shortages.

See the [commerce foundation contract](../../../../docs/database/commerce-foundation-implementation.md) for the APIs, state guards and lock order.

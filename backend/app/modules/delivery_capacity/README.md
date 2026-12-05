# delivery capacity

Delivery Capacity owns effective workload policies and store windows. Estimates use both order and item-unit limits. Generation rechecks hours and exceptional closures and preserves counters already recorded on an existing window.

Advisory reads leave the counters untouched. Revision `0012` adds order-linked workload holds and atomic cancellation, expiry and safety release. Checkout coordinates these holds with Inventory in one PostgreSQL transaction. The [delivery foundation](../../../../docs/database/delivery-foundation-implementation.md) and [commerce contract](../../../../docs/database/commerce-foundation-implementation.md) describe both paths.

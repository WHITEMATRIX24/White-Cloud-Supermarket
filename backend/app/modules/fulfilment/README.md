# fulfilment

Order confirmation creates one store-scoped pick task and snapshots the requested item quantities. Pickers can claim tasks or receive assignments from a Manager. A scan must identify a live firm allocation and match its SKU, lot and bin. The first verified pick consumes committed capacity. Every pick moves reserved stock into picked custody and records a stock movement with zero physical delta.

Short picks hold the affected lot and attempt replacement in expiry order. A Manager can cancel any unresolved quantity. The adjustment uses the original unit price and tax snapshot. An online order queues a refund and a pay-at-door order uses its adjusted collection amount. An order with no fulfilable units cancels and releases any eligible capacity.

Packing requires every remaining unit to be picked, assigned to a bag and sealed. Bag labels are unique and scan events are durable. Cancellation after picking and recalls create physical unpick work. Unpick requires matching the recorded lot, bin, quantities and bag labels. It restores eligible units to sellable custody or moves them to blocked custody. Dispatch and inventory review serialize on the same SKU locks.

Assigned pickers may delete OPEN bags during picking. The bag is voided and its label remains retired; immutable contents remain in history, but no longer count toward packing or unpick label verification. Released quantities are recorded in the audit log. Picked custody and inventory remain unchanged. SEALED, DISPATCHED and VOIDED bags cannot be deleted.

### Delivery-delay recovery

Manager-only recovery endpoints expose the live slot and current blocking reasons, revalidate the full reservation and picked custody, transfer a pre-dispatch commitment to a future eligible slot with recorded customer agreement, or initiate guarded cancellation. The original order and collection snapshots are immutable; active capacity is the effective delivery window. A rescheduling event appears in the customer inbox (not an SMS). Expired or suspended slots block picking, packing and initial dispatch. Existing exception rows remain historical audit records.

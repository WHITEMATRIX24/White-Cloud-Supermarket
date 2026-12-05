# White Cloud Supermarket — Inventory and Reservations ERD

**Design stage** — Phase 2.2 · Draft 0.1

**Baseline** — Workflow v2, sections 7–9, 14–15 and 19–21. The [catalogue ERD](catalogue-ingestion-authenticity-erd.md) defines sellable SKUs and pinned label versions.

Migration `0006_inventory_receiving` implements one initial bin and lot per submitted line, with the line ordinal on `lots`. Separate receipt lines and split-line receiving remain planned.

Revision `0008_catalogue_publication` adds [manual lot release and hold](catalogue-publication-implementation.md). Reserved or picked stock requires a future reconciliation handler before holds can commit.

Revision `0009_product_ingestion` records the legacy blocked cause and validates recognized supplier purchase references. [Revision `0010_inventory_integrity`](inventory-integrity-implementation.md) adds current per-bin balances, cause-specific custody, stock counts, reviewed dispositions, and reconciliation. Holds that require allocation support persist a safety flag and an exception.

[Revision `0012_commerce_foundation`](commerce-foundation-implementation.md) implements order-linked stock reservations and bin allocation rows. Expiry or cancellation releases both stock and delivery workload. The order coordinator reconciles safety holds against exact eligible replacement lots.

## Receiving and custody

```mermaid
erDiagram
    STORES ||--o{ STOCK_RECEIPTS : receives
    SUPPLIERS ||--o{ STOCK_RECEIPTS : supplies
    SUPPLIERS ||--o{ SUPPLIER_ACCEPTANCE_DECISIONS : reviewed_in
    STOCK_RECEIPTS ||--|{ LOTS : creates
    STORES ||--o{ BINS : houses
    SKUS ||--o{ STORE_INVENTORY : grouped_by
    STORES ||--o{ STORE_INVENTORY : tracks
    STORE_INVENTORY ||--o{ LOTS : summarizes
    PRODUCT_VERSIONS ||--o{ LOTS : identifies
    PRODUCT_LABEL_VERSIONS ||--o{ LOTS : labels
    LOTS ||--o{ LOT_BIN_BALANCES : occupies
    BINS ||--o{ LOT_BIN_BALANCES : contains
    LOT_BIN_BALANCES ||--o{ BLOCKED_CUSTODY : classifies
    LOTS ||--o{ STOCK_MOVEMENTS : reconciles
    STOCK_MOVEMENTS ||--o| STOCK_MOVEMENT_DETAILS : snapshots
    LOT_BIN_BALANCES ||--o{ STOCK_COUNT_LINES : counts
    STOCK_COUNT_SESSIONS ||--|{ STOCK_COUNT_LINES : captures
    STOCK_COUNT_LINES o|--o{ INVENTORY_REQUESTS : motivates
    LOT_BIN_BALANCES ||--o{ INVENTORY_REQUESTS : affects
    LOT_BIN_BALANCES ||--o{ INVENTORY_DAMAGE_OBSERVATIONS : documents
    LOTS o|--o{ INVENTORY_EXCEPTIONS : affects
    STORES ||--o{ INVENTORY_RECONCILIATION_RUNS : reports
```

| Entity | Key fields and invariants |
|---|---|
| `supplier_acceptance_decisions` | Supplier ID from Catalogue, affected store scope, evidence, decision, actor and effective time. Inventory consults the current acceptance decision and records its reference on receiving or release. |
| `stock_receipts` | `id`, `store_id`, `supplier_id`, `received_by`, purchase/invoice reference, `client_event_id`, request fingerprint, `received_at`. Unique `(store_id, client_event_id)`. Receipt capture requests may be queued offline. Posting requires an authenticated Receiver assigned to the store. |
| `lots` | `id`, `stock_receipt_id`, `line_number`, `store_id`, `sku_id`, original `bin_id`, batch, printed dates, exact version and label, pack MRP, safety hold, status and balances. Multiple receipts may contain the same manufacturer batch. |
| `bins`, `lot_bin_balances`, `blocked_custody` | Bins have unique store codes. A lot can occupy multiple bins in the same store. Each location tracks all five stock buckets and blocked quantities by cause. Staff can quarantine in place when physical segregation is pending. |
| `store_inventory` | Primary key `(store_id, sku_id)`, five bucket balances and a concurrency version. Totals must equal the sum of lot balances. `available` derives from `sellable_on_hand - reserved`. The selling service filters for current eligibility at read time, including label version and shelf life. |
| `stock_movements`, `stock_movement_details` | Append-only deltas with unique operation and sequence. Inventory integrity commands add immutable snapshots of lot, bin, blocked custody and summary before and after the movement. |
| `stock_count_sessions`, `stock_count_lines` | Store, counter, expected physical and scoped SKU revision, observed lot and bin, discrepancy, evidence and timestamps. The first submission freezes observations. A recount links a separate session. |
| `inventory_requests` | Loss adjustments link the count line and remove sellable units. Disposal removes eligible blocked quantities. Both record evidence, a maker, an independent reviewer, revisions and execution state. |

Use nonnegative integer units for persisted balances. On both `lots` and `store_inventory`, enforce `physical_on_hand = sellable_on_hand + picked_for_orders + blocked_on_hand` and `0 <= reserved <= sellable_on_hand`. A reservation is a claim on sellable units. It never adds to total units under custody.

### Movement effects

For a positive quantity `q`, apply matching changes to the lot, store summary and the relevant locations. For adjustments and wastage, the owning service computes the appropriate sellable or blocked delta before posting the event.

| Movement | Physical | Sellable | Reserved | Picked | Blocked |
|---|---:|---:|---:|---:|---:|
| Receipt to sellable | +q | +q | 0 | 0 | 0 |
| Receipt to blocked | +q | 0 | 0 | 0 | +q |
| Reserve or reallocate in | 0 | 0 | +q | 0 | 0 |
| Release or reallocate out | 0 | 0 | −q | 0 | 0 |
| Pick | 0 | −q | −q | +q | 0 |
| Unpick to sellable | 0 | +q | 0 | −q | 0 |
| Unpick to blocked | 0 | 0 | 0 | −q | +q |
| Dispatch | −q | 0 | 0 | −q | 0 |
| Quarantine hold after reconciliation | 0 | −q | 0 | 0 | +q |
| Quarantine release or approved return restock | 0 | +q | 0 | 0 | −q |
| Returned unit received | +q | 0 | 0 | 0 | +q |

Record bin moves as location changes with zero lot-bucket deltas when custody and eligibility stay the same. A wastage movement decreases physical and the applicable storage bucket. Reconcile allocations before reducing sellable quantity. Reconcile picked custody before an adjustment affects staged stock. Compare persisted counters against ledger-derived counters nightly and surface discrepancies for investigation.

## Reservations and fulfilment handoff

```mermaid
erDiagram
    ORDERS ||--o{ RESERVATIONS : owns
    RESERVATIONS ||--|{ RESERVATION_LINES : contains
    ORDER_ITEMS ||--o{ RESERVATION_LINES : references
    RESERVATION_LINES ||--o{ RESERVATION_ALLOCATIONS : allocates
    LOTS ||--o{ RESERVATION_ALLOCATIONS : supplies
    LOT_BIN_BALANCES ||--o{ RESERVATION_ALLOCATIONS : locates
    ORDERS ||--o{ ORDER_EXCEPTIONS : reports
    RESERVATION_ALLOCATIONS ||--o{ PICKED_UNITS : consumes
    BAGS o|--o{ PICKED_UNITS : stages
    ORDER_ITEMS ||--o{ INVENTORY_EXCEPTIONS : reports
    LOTS ||--o{ INVENTORY_EXCEPTIONS : affects
```

| Entity | Key fields and invariants |
|---|---|
| `reservations` | `id`, `order_id`, store, generation, state, `created_at`, `expires_at` and `closed_at`. Unique order/generation and at most one live generation per order. |
| `reservation_lines` | `id`, `reservation_id`, `order_item_id`, `sku_id`, requested quantity and catalogue version snapshot. Unique `(reservation_id, order_item_id)`. Replacement lots must meet the original item’s pinned label and price/MRP eligibility. |
| `reservation_allocations` | Reservation line, scoped lot and bin, original quantity, picked and released quantities, and the reservation ledger movement. Remaining is `allocated - picked - released`. A replacement adds an allocation and preserves the older row. |
| `picked_units` | Allocation, lot, order item, quantity, current custody disposition and optional bag. Records partial picks and traces each unit group through unpick or dispatch. Fulfilment owns bags and unpick tasks and calls Inventory to post custody changes. |
| `inventory_exceptions` | Order/item, affected lot, exact short quantity, reason, origin operation, status and resolution details. Deduplicate retries by source operation and affected reservation allocation or picked unit group. |

| State movement | Guard |
|---|---|
| `ACTIVE → FIRM` | Verified online payment while live. An accepted pay-at-door order creates `FIRM` directly. |
| `ACTIVE → EXPIRED` | Channel deadline reached. Release allocations and temporary capacity in the same transaction. Default hold is 10 minutes for app orders and 30 minutes for phone payment links. |
| `ACTIVE → RELEASED` | Explicit cancellation or terminal payment failure. Release stock and capacity together. |
| `FIRM → CLOSED` | All remaining allocations consumed or explicitly short-picked and released. |
| `FIRM → RELEASED` | Authorized cancellation releases the remaining unpicked units. Picked stock is handled by unpick tasks. |

Terminal reservations are immutable history. A late verified payment within the order grace window can create a new generation only when the entire order’s stock and capacity are reacquired in one transaction. Orders and Payments own their decisions after reacquisition fails or succeeds.

## Transaction protocol

1. **Reserve.** Orders supplies the order, item snapshots and capacity requirements. Validate store and exact product eligibility through Catalogue. Lock store/SKU summaries in sorted key order, then lock candidate lots by first-expiry-first-out (FEFO), with stable lot ID breaking ties. Capture both stock and capacity or roll back the attempt. Inventory remains the owner of stock writes.
2. **Pick.** Validate the task, store, product scan and current eligibility through the owning services. Consume the remaining quantity from its reserved lot, post the movement, and record staged units atomically. Wrong scans or invalid lots leave the allocation unchanged pending reconciliation.
3. **Hold, expiry or recall.** Revalidate affected lots under the same stock locks. Prioritize FIRM reservations by order confirmation time, then ACTIVE by reservation creation time, then stable order and allocation IDs. Move claims to exact eligible replacements in FEFO order. Release only the uncovered units and record exceptions. Orders cancels any payment-pending order that loses full coverage and releases its other allocations and capacity. Confirmed orders go through short-pick resolution, or cancel if nothing remains.
4. **Pre-dispatch hold.** Immediately move affected staged units from picked to blocked and invalidate dispatch eligibility. Keep the physical segregation task pending until staff scan the destination. Existing accounting movements must not be posted a second time on the scan. Fulfilment voids any affected sealed bag labels and repacks if eligible units remain.
5. **Dispatch and return.** Post dispatch only after all required bag scans and the order’s cancellation and exception checks. Decrease picked and physical quantities as custody leaves the store. On return, reconcile against the dispatched groups and receive the returned quantity into blocked custody. Release after inspection only when the current disposition policy allows it.

The checkout coordinator locks the store configuration row, order, capacity window, sorted SKU rows, and store/SKU, lot, bin and custody rows. FEFO determines allocation priority after locks are held. Warehouse safety commands persist the eligibility fence under existing inventory locks. The order coordinator discovers affected orders and rechecks their claims under the shared commerce lock order. Confirmed-order priority precedes pending orders. Future payment confirmation and dispatch must recheck safety and capacity through this protocol.

For retries, record the operation key and fingerprint in the same transaction as each durable outcome. Matching retries return the original committed outcome. A different payload using the same key is a conflict. External refund and notification calls run after commit from durable commands with stable provider idempotency keys.

## Implementation acceptance

- Two concurrent checkouts for the last units produce exactly one successful allocation and no capacity or reservation leak.
- A duplicate offline receipt creates one receipt and one movement per original lot. A differing payload fails without changing stock.
- A hold reassigns FIRM claims before ACTIVE claims, produces exact shortages and preserves both bucket equations. A pre-dispatch hold prevents bag dispatch and decrements picked stock once.
- Wrong scans, stale count versions and missing store authorization produce zero stock movements. Manager and Super Admin receipt attempts fail.
- Expired reservations release exactly once. Late success creates a new generation only for full reacquisition. Prior generations stay terminal.
- Checkout never allocates from mismatched label versions, expired lots or quarantined locations. A listing cutover cannot strand a live old-version allocation.
- Reconcile summary and lot balances against the ledger for receipt, reservation, pick, unpick, dispatch, return and write-off sequences.

Open policy inputs include receipt evidence retention, supplier acceptance criteria, timestamps used for date-only printed expiry, shelf-life thresholds, stock adjustment approval thresholds and food return disposition. Implementations should use explicit configuration and fail closed when required facts are missing.

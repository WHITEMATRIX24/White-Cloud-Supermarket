# Inventory integrity implementation

Revision `0010_inventory_integrity` follows `0009_product_ingestion`. Its upgrade copies each legacy lot’s five balances into the original receiving bin and copies its existing blocked cause for the blocked quantity. Unknown custody stays `UNCLASSIFIED`. Current stock and historical ledger entries are preserved. A downgrade collapses new or mixed causes to `UNCLASSIFIED` and places safety-locked live lots into held status before removing the new schema.

## Data dictionary

| Record | Key fields and constraints |
|---|---|
| `lots` | `safety_hold` excludes the whole lot when an operational transition requires reconciliation. `bin_id` identifies the original receiving bin. `blocked_cause` summarizes legacy clients' view as the single cause, `MIXED`, or `NONE`. |
| `lot_bin_balances` | Primary key `(lot_id, bin_id)`, a scoped FK to both the lot and bin, and five nonnegative stock buckets. Rows with zero balances preserve historical count and disposal references. |
| `blocked_custody` | Primary key `(lot_id, bin_id, cause)` with a strictly positive quantity. Causes cover receiving, authenticity hold, expiry, short shelf life, missing expiry, damage, recall, returned goods, other holds and unclassified legacy stock. |
| `stock_movement_details` | Append-only one-to-one detail for new movement operations, with before/after lot, bin, cause and store/SKU balances, request UUID and optional approving actor. |
| `stock_count_sessions`, `stock_count_lines` | Store, assigned counter, optional original session, review state and timestamps. Each line references one lot and bin and therefore its SKU. It records the expected physical quantity, captured store/SKU revision, observed physical units, discrepancy, observation time, evidence and remarks. A database trigger freezes each line after its first observation. |
| `inventory_requests` | A count loss or a disposal linked to its exact bin, request maker, evidence, reason, inventory revision and independently reviewed decision. One pending or approved adjustment per count line. |
| `inventory_damage_observations` | Append-only lot/bin, cause, quantity, revision, reason, evidence, actor, captured time, idempotency request and deferred status. Also captures operational and recall holds. |
| `inventory_reconciliation_runs`, `inventory_exceptions` | Append-only reports with immutable findings. Exceptions track the issue scope and code, first and latest detection, acknowledgment and resolution timestamps. Reconciliation deduplicates current issues and can close a finding when a later run confirms the condition cleared. |

## Counts and dispositions

An assigned Receiver opens a session against explicit lot/bin locations. The server snapshots expected physical quantities and the current store/SKU revision. Capture observed units and time on the device, then submit every line against its original revision. The server validates scope and evidence and retains a stale observation even if stock has changed. A stale or rejected review requires a linked recount of the same locations. Any movement for that SKU in the store invalidates the earlier snapshot, including an internal bin movement. If one approved correction advances the shared revision, further discrepancies for that SKU require a fresh count.

A Manager or Super Admin uses MFA and must be independent of the counter and request maker. A loss adjustment requires a reviewed count, the exact negative discrepancy, a private evidence ID, and a current revision. It reduces physical and sellable stock in the observed bin. A count surplus goes through ordinary receiving and authenticity checks. Disposals are separate requests for damage, expiry or short shelf-life units already in blocked custody. Approval deducts the corresponding cause quantity and physical bucket. Approval and stock execution commit together. An authorized rejection records a decision and leaves counters intact.

Damage can be recorded against sellable stock or a specified receiving/authenticity quantity. Units remain physically on hand until authorized disposal. A recall uses Manager scope. An authenticity release touches only receiving and authenticity causes and still rechecks Catalogue’s eligibility gates. Damaged, recalled, returned and unclassified stock have no generic release route. Affected reserved or picked stock and inconsistent custody create a durable safety hold and an exception where applicable. Exception acknowledgment records review without removing the lock.

## Locks, accounting and maintenance

Inventory writes acquire sorted SKU locks, then store/SKU summaries, lots, bin rows and per-bin causes. Count session or disposition request locks precede stock locks. Eligibility and policy are rechecked at execution. Bin moves stay within the store, preserve all lot and summary balances, and require an active destination. Redis delivers jobs and never stores stock. PostgreSQL constraints enforce physical = sellable + picked + blocked and 0 ≤ reserved ≤ sellable for summaries, lots and bins. Available equals sellable minus reserved at each level. Cross-row balances are updated in one transaction, with later reconciliation against underlying lots, bins, causes and the append-only ledger.

Ledger types are `RECEIPT`, `QUARANTINE_HOLD`, `QUARANTINE_RELEASE`, `ADJUSTMENT`, `WASTAGE` and `BIN_MOVE`. A bin move posts zero aggregate deltas and identifies the changed bins through before/after snapshots. Expiry holds preserve physical stock. The legacy full-lot authenticity decision can reclassify already-blocked custody with zero bucket change and records the decision and audit. Committed writes retain a UUID request and actor or scheduled job correlation.

The printed expiry day is unavailable starting at midnight in the store timezone. The minimum date is today plus at least one day, or the longer category shelf-life interval. Packaged foods and mandatory-expiry categories require a printed date. The public catalogue and the FEFO query apply these rules at request time, even between worker sweeps. FEFO orders by expiry with missing optional dates last and uses stable lot ID as the tie-breaker. Call `eligible_allocation_lots` again under the stock locks before a future allocation.

The single Compose `beat` service schedules `inventory.expire` every 900 seconds and `inventory.reconcile` every 86,400 seconds by default. Set `INVENTORY_EXPIRY_INTERVAL_SECONDS`, `INVENTORY_RECONCILIATION_INTERVAL_SECONDS`, and `INVENTORY_NEAR_EXPIRY_DAYS` to tune operating intervals and the seven-day near-expiry view. Each expiry sweep re-evaluates the current category policy for every active store using lot transactions. Already-blocked stock stays blocked when a policy relaxes. Reconciliation serializes per store, deduplicates task retries, compares balances, reports missing references and unsupported allocations, and never repairs or rewrites stock.

## API contract

Receiver home shows **Expired Stock**. Its badge counts batch and bin pairs ready for a request. The store-scoped `GET /v1/staff/stores/{store_id}/inventory/expired-stock` uses the disposal permission and returns the total and a page ordered by expiry. Only quantities already blocked for expiry appear. Reserved and picked lots, unrelated safety holds and bins with a pending expiry request are excluded. See [expired pack recovery](../architecture/combo-types.md#expired-pack-recovery) for store assemblies.

Select **Request disposal**, confirm the physical count, attach a label photo and select **Submit for approval** while online. Keep the stock separate. A different authorized reviewer decides the request in Admin under **Inventory > Adjustment and disposal requests**. Approval records wastage. Remaining quantities become eligible again after a partial approval. Reject stale requests before submitting a fresh count.

**Inventory health** counts store SKUs without an open issue separately from the number of open findings. Critical findings include safety holds, negative stock, missing store stock records, ineligible sellable stock and reservation or picking mismatches. Other findings need attention. Reviewed issues remain open until resolved. The latest stock check compares records and does not certify a physical count. The previous checks list includes automatic and manual checks, newest first.

All paths are relative to `/v1`. Writes require a UUID `Idempotency-Key`. Pagination uses `after` from `next_after`. An expiry page may be short after applying current policy, so clients follow the cursor until it is absent.

| Prefix | Method and resource | Access |
|---|---|---|
| `/staff/stores/{store_id}/inventory` | GET `/summaries`, `/lots`, `/lots/{lot_id}`, `/expiry` | Scoped staff with receipt review |
| Staff inventory | POST `/counts`, `/counts/{session_id}/submit`; GET `/counts/{session_id}` | Assigned Receiver captures; scoped receipt review can read |
| Staff inventory | POST `/adjustments`, `/disposals`, `/damage-reports`, `/bin-transfers` | Assigned Receiver; recalls require Manager decision permission |
| `/manager/stores/{store_id}/inventory` | GET `/counts`, `/requests`, `/damage-reports`; POST `/counts/{session_id}/review`, `/requests/{request_id}/decision` | Scoped Manager or Super Admin with MFA |
| Manager inventory | GET `/health`, `/exceptions`, `/reconciliation`, `/reconciliation/{run_id}`; POST `/exceptions/{exception_id}/acknowledge`, `/reconciliation` | Scoped Manager or Super Admin with MFA |

## Reservation handoff

Before enabling reservations, implement allocation-based verification, atomic reallocation, shortage and order exceptions, and invalidation of dispatch and picked custody. Order and capacity locks precede stock locks. Acquire shared stock locks in the same physical order and allocate eligible units in FEFO order. Recall release, return intake, reservation changes, checkout, payments and fulfilment remain outside this revision.

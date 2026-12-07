# Customer addresses and delivery foundation

Migration `0011_delivery_foundation` follows `0010_inventory_integrity`. It adds addresses, operating schedules and closures, delivery tax and fee versions, capacity policies and capacity windows. It preserves existing store coverage and inventory data. PostgreSQL’s `btree_gist` extension in the `public` schema supplies the store, area and classification keys used by the exclusion constraints.

## Physical data dictionary

| Table | Keys and invariants |
|---|---|
| `customer_addresses` | UUID and customer profile FK. Recipient name and phone, label, building, street, locality, optional landmark, city, state, postal code, country, coordinates and instructions. Active rows have an empty `archived_at`. A partial unique index permits one active default per customer. Every edit or default change increments the row revision. |
| `store_schedules` | UUID, store, effective local date range, store revision, author, reason and timestamp. Local date ranges are half-open and cannot overlap within a store. |
| `store_operating_hours` | Schedule, weekday and opening minute form the key. The closing minute is exclusive. Intervals in a weekday cannot overlap. An omitted day is closed. |
| `store_closures` | UUID, store, UTC start/end, reason and author. A cancellation keeps the original period and records its actor, reason, timestamp and revision. |
| `delivery_tax_profiles` | Tax classification FK, immutable period and version, configured rate in basis points and inclusive treatment, author and reason. Each profile covers the complete effective period of any fee rule that references it. |
| `delivery_fee_rules` | Composite FK to the store and service-area assignment. Immutable fee in INR paise, referenced tax profile, UTC half-open period, status, revision, actor and reason. Periods cannot overlap for a store/area pair. |
| `capacity_policies` | Store, immutable UTC half-open period, duration in minutes, maximum orders and item units, status, revision, actor and reason. Periods cannot overlap for one store. |
| `capacity_windows` | Store and UTC bounds, composite FK to the immutable policy and its limits, held/committed/consumed counters in both dimensions, status and revision. A store has a unique window start and zero overlapping windows. Each counter is nonnegative and the sum in each dimension is bounded by its maximum. |

## Addresses and serviceability

Customers can retrieve and revise their own addresses. The API trims whitespace from six-digit Indian postal codes, normalizes formatted ten-digit Indian numbers to `+91`, and accepts international E.164 numbers. Coordinates may be omitted and must otherwise be supplied as a bounded pair. Archiving clears the default if needed. Setting another default increments the prior default’s revision as well. Address responses use `Cache-Control: private, no-store`. Audit and replay results carry the address ID and revision without recipient, phone or street information. Orders will store immutable destination and contact snapshots and re-evaluate current store selection.

The original public `GET /v1/serviceability` remains a geographic lookup. Set `operational=true` for current store state and the next operating interval. Customer address lookups use operational serviceability by default. The service filters by active postal coverage, service area, store, legal entity and assignment. It uses existing assignment priority, then stable store code and service-area code. It selects the first store in that order with capacity for the requested workload within seven days. If none qualifies, the highest-priority active mapping supplies the operational status. A selected store without a configured fee returns an explicit pricing error. The estimate uses the rule effective at request time and leaves the fee and tax inputs available for later checkout validation. The fee estimate includes the configured tax profile and its input values. Order taxes and delivery charges are calculated in a future checkout transaction.

## Operating hours and capacity

Weekdays run from Monday `0` to Sunday `6` in the configured store timezone. Split overnight hours at `24:00` and add the continuation to the next weekday at `00:00`. Time conversion uses the first occurrence of a repeated clock boundary. An interval with a nonexistent local boundary is excluded. Closures override hours, even if published windows already exist. Partial closure overlaps suppress the entire affected capacity window. Existing counters and window records remain available for investigation. Cancellation re-enables eligible windows under current policy.

Capacity windows default to 30 minutes and roll from the opening time or a later policy start. Only complete windows wholly inside applicable operating hours and policy bounds are eligible. A half-open time range uses its start inclusively and its end exclusively. The estimate uses the earliest fitting window and an advisory workload range. The workload start is the later of the current time and the window start. Travel times and customer-selectable slots are outside this contract.

Estimation reads any persisted counters and considers eligible future windows which an administrator can materialize. Estimates do not create rows or change counters. Generation locks the store configuration row, re-evaluates operating hours, closures and policy, and inserts eligible intersecting windows within a bounded horizon. It reuses existing exact windows and preserves their counters. Fees, schedules and capacity policies are append-only finite intervals. Configure the successor at the previous interval’s exclusive end. An immutable `DISABLED` version can represent an intentional fee or capacity gap. Policy changes cannot reprice or reduce an existing window. Closures handle urgent pauses in service.

## API contract

All paths are under `/v1`. Write commands use a UUID `Idempotency-Key`. Address writes and configuration changes return the committed result on replay with the same key and payload.

| API prefix | Operations |
|---|---|
| `/customer/addresses` | List and create. Read or replace `/{address_id}`. Post `/archive` or `/default` for the address. Read `/serviceability` or `/delivery-estimate` using the saved address. |
| `/serviceability` | Public postcode coverage with optional operational data. |
| `/admin/stores/{store_id}` | Post operating schedules, closures, closure cancellation, fee rules, capacity policies and capacity window generation. |
| `/admin/delivery-tax-profiles` | List and create profiles backed by existing reviewed taxation classifications. |
| `/manager/stores/{store_id}` | Read operating schedules, closures, fee rules, capacity policies, current and future persisted capacity windows, and operational availability. |

Manager reads require `delivery.monitor` and store scope. Super Admin schedule/closure writes require `platform.stores.manage`. Fee, tax and capacity writes require `platform.rules.manage`. Staff privileges require an MFA-verified session. Configuration and generation events record the actor, store, request UUID and action.

## Transactional allocation handoff

[Revision `0012`](commerce-foundation-implementation.md) adds real order identities and scoped allocation FKs. The checkout coordinator acquires the store configuration lock before order, window and stock locks. It rechecks current policy and atomically holds stock and workload in PostgreSQL.

The allocation lifecycle is `HELD → COMMITTED → CONSUMED`. Release a hold on expiry or cancellation. A committed allocation can be released before picking begins. Consumed workload remains recorded after picking starts, including failed delivery. Closure creation will require an order coordinator to handle already allocated work when that workflow is enabled. Inventory and capacity remain PostgreSQL-authoritative.
## Staff delivery reads and return handoff

The Staff app reads active attempt and collection state, outstanding and returned bag counts, and relevant unresolved delivery exceptions. The assigned Rider can call the address contact during an active attempt and read their own settled cash records in that store. Receipt submission permission authorizes physical receipt of a known returned bag from an eligible failed delivery. Delivery monitoring, reattempt, return disposition and closure retain Manager permission. All writes reuse the existing delivery, return and custody records. [Security and permissions](../architecture/security-and-permissions.md)

# Admin Next.js application

Managers use Staff credentials and MFA and select one of their active Manager store assignments. Super Admins can use any store and open platform workspaces. The application displays the current role and store in its branded shell. Query keys include the identity, store, operation and filters. Changing stores resets the visible workspace and its operational queries. The backend evaluates the current assignment and permission for every protected operation. [Security and permissions](../architecture/security-and-permissions.md)

| Workspace | Current implementation |
| --- | --- |
| Overview | Scoped operational alerts, day range, daily order chart, navigation from the headline metrics, refresh, and availability. |
| Orders | Order board with exact reference and status, order exceptions, accepted quote reference and pricing snapshot, reservation history, allocations, capacity history, payment, and guarded cancellation. |
| Catalogue | Product and ingestion review, immutable revisions, version and label references, SKU barcodes, categories, suppliers, tax classifications, private evidence, product media, lot authenticity, prices, listings, and publication. Category publication policy requires Super Admin. |
| Inventory | Server stock summaries, lots and bin balances, expiry, counts, adjustments and disposals, damage observations, reconciliation and exception acknowledgment. Safety flags retain their own review rules. |
| Fulfilment | Pick task detail, lots, bins, scans, bags, assignments, short-pick review and cancellation resolution. Ordinary custody scans require the existing Staff roles. |
| Delivery | Rider assignments, attempt history, verified proof timestamp, dispatch scans, failure reasons, collection state, authorized reattempt, return disposition, and cash settlement history. |
| Support | Case list, case history and messages, state transitions, guarded refunds, and offline payout evidence where applicable. |
| Payments and documents | Per-order payment attempts, verified captures, refund status, invoice and credit-note registers, scoped documents and printable views. |
| Delivery planning | Availability, schedules, closures, fee rules, capacity policies and windows. Super Admin configuration uses the existing revision and reconciliation commands. |
| Notifications | Scoped outbox lists and safe per-event attempt detail. Super Admin controls approved templates and replay. |
| Platform, staff access, tax, and audit | Super Admin screens for legal entities, stores, areas and postcode coverage, staff assignments and MFA enrollment status, tax policy inputs, notification templates, and read-only audit history. |

The app uses backend cursors where a list supports them and filters the returned rows on bounded lists. Read and write requests use a narrow operation allowlist generated from OpenAPI. Decision forms show the fields defined by the contract and require confirmation. Complex object and array fields accept JSON. Commands carry UUID idempotency keys, and conflicts require a fresh read. Private evidence and fiscal documents use scoped reads with private cache policy. [API integration guide](api-integration-guide.md)

See the implementation report for browser evidence, contract boundaries, and remaining acceptance items. [Implementation report](admin-web-implementation-report.md)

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
| Payment reconciliation | Store-scoped attempt and refund queues with cursors, filters, capture and refund accounting, provider events, safe reconciliation checks, and detailed processing outcomes. |
| Operational decisions | Paginated views for data, product and lot authenticity, revisions, publication and prices, and inventory actions. Evidence links use the existing private store-scoped contract. |
| Operational reports | Eight branded print views. Dated reports use the store's time zone. Inventory reads current balances at generation time. All report reads use the selected scope and private no-store responses. |
| Delivery planning | Availability, schedules, closures, fee rules, capacity policies and windows. Super Admin configuration uses the existing revision and reconciliation commands. |
| Notifications | Scoped outbox lists and safe per-event attempt detail. Super Admin controls approved templates and replay. |
| Platform, staff access, tax, and audit | Super Admin screens for legal entities, store activation and deactivation readiness, lifecycle history, postcode coverage, searchable staff accounts, credential enrollment and reset, assignment and session revocation, MFA status, tax policy, templates, and read-only audit history. |

The app uses backend cursors where a list supports them and filters the returned rows on bounded lists. Read and write requests use an operation allowlist generated from OpenAPI. Decision forms present structured fields and scoped lookups for declared schemas. Technical objects with open-ended keys use JSON. Commands carry UUID idempotency keys. An uncertain response keeps the original request available for exact retry. A revision conflict reloads the record and asks for renewed confirmation. Session data is encrypted and shared through Redis. Private evidence, reports and fiscal documents use scoped reads with a private cache policy. [API integration guide](api-integration-guide.md)

See the implementation report for browser evidence, contract boundaries, and remaining acceptance items. [Implementation report](admin-web-implementation-report.md)

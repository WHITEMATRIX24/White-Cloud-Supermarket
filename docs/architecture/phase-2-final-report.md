# White Cloud Supermarket Phase 2 verification

## Status

All five Phase 2 batches are implemented and verified locally. The local database is at `0022_business_operations`. The OpenAPI contract contains 173 operations across 164 paths. The Customer, Staff and Admin applications have specifications and starter projects.

## Implementation inventory

| Checkpoint | Files and implemented scope |
| --- | --- |
| `249de7c` | Baseline Phase 2 modules and migrations through `0015`, including catalogue, inventory, identity, delivery capacity, order checkout, hosted payment and assisted order APIs |
| `be624e8` | Fulfilment and delivery modules and revisions `0016` through `0020`, including pick scans, bags, rider tasks, dispatch, proof, returns, cash settlement and shortage resolution |
| `688f16d` | Support, invoices, tax, approved media and notifications in `0021` and `0022`, including provider interfaces, policy and operations documentation |
| `4ed5696` | Master ERD, complete physical data dictionary, domain diagrams, state machines, transaction contracts, permission matrix, client specifications and migration map |
| Commit containing this report | Added the CI workflow, OpenAPI consistency script and this report. Updated inventory reconciliation, fulfilment custody reads, dependency bounds, integration tests, tracker and local runbook. |

The history of each checkpoint records exact additions and modifications. The [migration map](../database/migration-dependency-map.md) identifies the schema change at each revision. The [physical dictionary](../database/master-data-dictionary.md) lists all 131 application tables with columns, keys, constraints, indexes and history guards.

Migrations `0013` to `0022` added payment attempt, event, capture, refund, consent, collection, pick, bag, dispatch, return, settlement, support, invoice, credit-note, notification and media records. They extended existing order, tax and eligibility rules. The final reconciliation and verification batch uses the existing schema and API paths.

Celery schedules inventory expiry and policy checks, inventory reconciliation, commerce hold and safety maintenance, payment reconciliation and refund processing, assisted link delivery and notification delivery. The API uses deterministic local hosted payment and notification adapters, a test-only Razorpay adapter, and a disabled-by-default MSG91 adapter. Test scenarios use injected notification, OCR and barcode stand-ins. Live SMS and payment service onboarding remain external work.

## Database and infrastructure

The complete 22-revision history applied from an empty PostgreSQL database. A disposable downgrade to `0020_fulfilment_resolution` followed by an upgrade passed. The earlier gates covered the relevant predecessors and the initial development database upgrade from `0012`. All live development migrations used the existing database. The isolated suite covers preservation of predecessor data, scoped FK enforcement, stock quantity and monetary constraints, uniqueness and overlapping schedules, and protected history. The development runbook describes [recovery and reconciliation](../runbooks/local-development.md#recovery-and-reconciliation).

The local API returned ready against the intended PostgreSQL database. Redis answered PING. The worker completed commerce, notification and assisted-payment tasks sent by the single Beat container. The API and S3-compatible storage publish only to loopback. PostgreSQL and Redis have no host port. PostgreSQL and storage use named volumes. An authenticated S3 read succeeded for a disposable object, and the same request anonymously returned HTTP 403. The temporary object was removed.

## Concurrency and lifecycle

| Scenario | Acceptance test and verified behavior |
| --- | --- |
| A. Successful online order | `test_online_order_from_ingestion_to_invoice_and_reconciliation` exercises an ingested draft, confirmed physical fields, independent approval, receipt, lot verification, release, listing, checkout, signed payment, picking, packing, dispatch, OTP delivery, invoice total and clean inventory reconciliation. |
| B. Assisted pay at door | `test_cash_and_otp_are_independent` verifies consented order entry, fulfilment, exact cash, separate proof, concurrent settlement, independent variance review and clean reconciliation. |
| C. Payment expiry | `test_expiry_and_capture_contend_for_the_same_reservation` verifies concurrent expiry and capture. The late-capture tests verify successful reacquisition and refund when stock or grace is unavailable. |
| D. Recall | `test_concurrent_checkout_and_quarantine_leave_no_unsafe_live_allocation`, the quarantine reallocation tests and `test_quarantine_wins_against_dispatch_under_same_sku_lock` verify reservation reconciliation, dispatch denial and authorized unpick into blocked custody. |
| E. Partial shortage | `test_partial_shortage_finishes_delivery_invoice_and_refund` verifies reviewed shortage cancellation, settled refund, fulfilment of remaining units and an invoice reduced by the pre-issue adjustment. |
| F. Failed delivery | `test_reattempt_preserves_first_dispatch_custody` verifies reattempt. The concurrent return test verifies receipt into blocked stock, disposition, refund settlement, support resolution and failed-order closure. |
| G. Support | `test_issued_invoice_and_credit_note_are_stable` verifies delivered-order support, reviewed adjustment, refund confirmation, credit note and resolution. Related tests exercise escalation and independent offline payout review. |
| H. Store closure | `test_concurrent_checkout_and_store_closure_cannot_keep_invalid_window` and `test_store_closure_reconciles_pending_and_protects_confirmed_orders` verify closure serialization, pending cancellation, confirmed-order exception and controlled cancellation plus refund request. |

The suite also exercises last-unit and last-window races, cancel versus pick, duplicate captures, overlapping refund requests, duplicate return receipt and cash settlement, concurrent invoice numbers for different orders and concurrent outbox claims.

The final suite on dedicated PostgreSQL and Redis collected 196 tests. **196 passed, 0 failed and 0 skipped**, with **181 reported warnings in 515.70 seconds** using Python 3.12.16 and pytest 9.2.0. The warnings summary contained Alembic configuration and Starlette test-client deprecations. The asyncio plug-in also emitted a startup configuration deprecation. Ruff lint and format verification, `alembic check` and the generated OpenAPI comparison passed. The rebuilt local API and scheduled jobs were checked separately.

Inventory reconciliation compares store totals, lots, bins, blocked classifications, movements, reserved allocations, picked scans and capacity. A targeted test introduces a picked-bin discrepancy and verifies that reconciliation reports it without changing the quantity. The lifecycle tests compare dispatch and return records with physical movement deltas, enforce capture and refund invariants, verify settlement uniqueness, reconcile document totals and verify outbox delivery state. Finance, document and messaging checks use their domain views and jobs. The runbook records the cross-domain operating procedure.

## Security and test environment

The integration suite exercises bearer session rotation, replay, expiry and suspension, OTP and MFA controls, cross-store and cross-owner denial, actor separation, authenticated payment webhooks, deduplication, safe evidence access, upload validation and audit immutability. The local checkout provider is isolated to local and test environments. Test credentials and objects are scoped to disposable fixtures. The workflow scans known secret formats in tracked files. These checks provide development evidence for a separate security review before launch.

The dependency advisory check prompted minimum version updates for cryptography and pytest. The rebuilt backend has cryptography 50.0.2 and pytest 9.2.0. The repeated advisory scan returned no matches among public backend dependencies. Bun checked 365 Admin dependencies and OSV checked 118 hosted Dart package versions without advisory matches. [Cryptography advisory](https://osv.dev/vulnerability/PYSEC-2026-3552) and [pytest advisory](https://osv.dev/vulnerability/PYSEC-2026-1845).

The Admin starter passed TypeScript and the production build. The build reported the starter's missing metadata base and Google Sans Flex fallback warnings. Both Flutter starters passed analysis and 32 tests each. The workflow YAML and shell steps passed local validation. Hosted GitHub Actions has no execution evidence because this repository has no remote configured.

## Contract references

- [Master ERD](../database/master-erd.md), [domain relationships](../database/domain-relationships.md) and [data dictionary](../database/master-data-dictionary.md).
- [Transaction contracts](transaction-contracts.md), [state machines](state-machines.md) and [permissions](security-and-permissions.md).
- [OpenAPI](../../contracts/openapi/v1.json), [API integration guide](../clients/api-integration-guide.md), [Customer app](../clients/customer-app-specification.md), [Staff app](../clients/staff-app-specification.md) and [Admin web](../clients/admin-web-specification.md).

## External dependencies and next phase

Operator decisions include the SMS provider, allowed collection stores, refund limits and escalation, recall and shelf-life policy, supplier eligibility and evidence retention. Production requires approved SMS templates and DLT where applicable, merchant onboarding and credentials, verified provider callbacks, and an approved privacy and backup policy. Review food labelling and authenticity, legal metrology, tax registration, invoice and credit-note treatment, and cash handling with the appropriate operational and professional reviewers before enabling a pilot. The [fiscal review](../runbooks/fiscal-review.md), [transactional messaging](../runbooks/transactional-messaging.md) and [intake providers](../runbooks/ingestion-providers.md) runbooks record those dependencies.

Development defaults are a ₹2,500 Manager refund limit per capture, ₹10,000 maximum assisted order value, a 30-minute phone-order hold and two delivery attempts. Before a pilot, operators should approve these values and any adjustment to proof, fiscal series, variance review and retention policy.

External barcode, licensed data, OCR, push and email credentials are deferred. Full Customer, Staff and Admin screens remain separate development work under the approved specifications. Plan implementation in the existing starters, followed by authorized test-provider onboarding and a reviewed pilot. Phase 2 checkpoints are local.

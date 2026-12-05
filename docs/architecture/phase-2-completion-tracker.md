# Phase 2 completion tracker

## Baseline

At the start of this work, the local development stack ran PostgreSQL, Redis, S3-compatible storage, the API, Celery worker and Celery Beat. The database was at `0012_commerce_foundation` with no Alembic schema drift. The Git baseline was `ff67b78`. The working tree already contained extensive Phase 2 changes, including migrations `0004` through `0012` and their tests. Batch checkpoints stage reviewed paths explicitly.

The implementation audit covered identity, catalogue, authenticity, ingestion, inventory and custody, addresses, serviceability, operating schedules, delivery charges and tax, capacity, carts, quote snapshots, orders and stock reservations. Customer and staff mobile apps and the Next.js client have scaffolds. The API has 101 operations before this batch. Checkout is opt-in and restricted to local and test environments. The existing commerce sweeper expires reservations and reacts to inventory and capacity changes. The payments, assisted orders, fulfilment, delivery, support, invoicing and notifications modules each require new work.

## Batch gates

| Batch | Status | Exit criteria |
| --- | --- | --- |
| 1. Commerce, payments and assisted orders | Verified | Hosted checkout, atomic verified capture and late reacquisition, refund accounting and reconciliation, scoped call-desk ordering, queued payment links, and pay-at-door. |
| 2. Fulfilment and delivery | Verified | Picking, packing, dispatch, delivery evidence, failed delivery, returns and cash settlement. Verified custody and dispatch races. |
| 3. Support, invoicing and integrations | Verified | Support actions, cess, invoices and credit notes, transactional outbox, notifications and media access. |
| 4. Architecture and client contracts | Verified | Master ERD, state and lock contracts, permissions, OpenAPI coverage and client integration instructions. |
| 5. Final validation | Verified | End-to-end scenarios A–H, migration validation, infrastructure and security checks, reconciliation and final report. |

Each batch needs lint and format checks, a dedicated full suite, migration and schema verification, applicable concurrency tests, OpenAPI verification, and a reviewed local Git checkpoint before the next batch starts.

The baseline suite passed all 158 tests on the dedicated Docker PostgreSQL and Redis stack.

## Batch 1 implementation

Migrations `0013_payment_capture`, `0014_assisted_orders`, and `0015_payment_accounting` add payment history, assisted-order consent, collection due, and refund accounting. The complete migration chain and the reversible path through `0012_commerce_foundation` passed on a fresh dedicated database. Both Alembic checks reported no schema drift. The versioned OpenAPI snapshot contains 113 operations.

The payments API and Celery worker use deterministic test observations and a test-credential-only Razorpay adapter. Capture confirmation locks the order before changing reservation and capacity state. Unusable or duplicate captured INR payments create durable refunds. The refund worker preserves the idempotency reference across retries and requires a matching provider observation before settlement. The Manager limit defaults to ₹2,500 per capture and can be configured. The assisted order value limit defaults to ₹10,000 per order. These are development defaults pending operator policy.

The call-desk API requires a scoped agent session, exact phone lookup, consent, and a read-back quote confirmation. The default phone reservation lasts 30 minutes. Phone orders queue payment-link delivery and can enter collection due only at explicitly enabled stores. The local sender and provider support end-to-end tests with no external traffic. Operational endpoints and configuration are described in the payments and assisted-orders module documentation.

The complete backend suite passed 171 tests against the dedicated PostgreSQL and Redis stack. `ruff check .` and `ruff format --check .` passed. The local development database is at `0015_payment_accounting` with no Alembic drift. The local API returned ready and served the same 106 snapshotted paths. The worker registered both payment tasks, and Beat dispatched the assisted payment-link job with the local sender disabled.

Git checkpoint `249de7c` covers the reviewed baseline dependencies required to run the Batch 1 code from a checkout. Batch 2 starts with picking from firm allocations, consumption of committed capacity, and immutable pick movements.

## Launch dependencies

The user does not currently have SMS provider configuration. Live SMS and payment credentials, approved message templates, merchant onboarding, external production end-to-end verification and production activation are deferred. Implementation and test verification use local services and deterministic provider behavior.

## Batch 2 implementation

Migrations `0016_fulfilment_picking` through `0020_fulfilment_resolution` add picking and bagging, rider task assignment and dispatch, verified delivery and collection, return receipts and cash settlements, and short-pick or cancellation resolution. All 13 fulfilment tests passed against PostgreSQL and Redis. The upgrade, downgrade to `0015_payment_accounting`, and re-upgrade passed on the dedicated verification database with no Alembic drift.

The local API is ready at `0020_fulfilment_resolution` and the OpenAPI snapshot covers 147 operations across 138 paths. Celery Beat dispatched commerce safety maintenance and the local worker completed it successfully. The full PostgreSQL and Redis regression suite passed 184 tests. Ruff lint and formatting passed. Git checkpoint `be624e8` records the verified Batch 2 files.

The short-pick adjustment stores the difference computed from the original tax inputs. Order checkout amounts remain available for audit. Confirmed cancellations queue any remaining online refund. Picked cancellations wait for physical unpick and Manager approval. The delivery OTP uses a separate secret and a test sender in verification. Failed deliveries with door payments stay open for approved offline refund evidence in Batch 3.

## Batch 3 implementation

Migrations `0021_notification_outbox` and `0022_business_operations` add the transactional outbox, notification history, store-scoped support, independently reviewed offline refunds, reviewed invoice policies and immutable documents, cess rate configuration, and approved public product-media metadata. All seven targeted tests passed using deterministic providers and a mocked MSG91 request. Both migrations passed downgrade and re-upgrade in the disposable test database. The local database is at `0022_business_operations` and the ready API matches the 173-operation OpenAPI snapshot.

The full backend regression suite passed 191 tests with PostgreSQL and Redis. Ruff lint and formatting passed. The migrated database contains 131 application tables matching the registered models. The local Beat scheduler dispatched notifications and the worker completed the jobs with SMS disabled. Real SMS and professional fiscal sign-off remain launch dependencies.

Git checkpoint `688f16d` records Batch 3.

## Batch 4 implementation

The [current architecture](OVERVIEW.md) links the implemented database, transaction, state, permission and client contracts. The physical dictionary and diagrams were built from PostgreSQL at `0022_business_operations` and cover 131 tables. The Pydantic OpenAPI model, operation IDs and every local schema reference passed validation. The ready API matched the 173-operation, 164-path snapshot. Customer, Staff and Admin screen specifications identify API dependencies requiring future frontend work.

Ruff and `alembic check` passed. The dedicated PostgreSQL and Redis suite passed 191 tests with 177 warnings in 471.84 seconds. This documentation batch adds no migrations. The last verified application revision is `0022_business_operations`. The next action is the final concurrency, lifecycle, infrastructure and CI verification.

Git checkpoint `4ed5696` records Batch 4.

## Batch 5 implementation

The [final report](phase-2-final-report.md) records the verified lifecycle, security, infrastructure and CI results. The complete final PostgreSQL and Redis regression collected and passed all 196 tests with zero failures, zero skips and 181 reported warnings in 515.70 seconds. Ruff, clean installation, disposable downgrade and re-upgrade, Alembic schema comparison and OpenAPI comparison passed. The local API, worker and scheduler were rebuilt with the audited dependencies and verified at `0022_business_operations`.

Both Flutter analysis runs and 32 tests per app passed. The Admin TypeScript check and build passed. Hosted CI is pending a configured remote. The final local Git checkpoint contains this record. All five Phase 2 batches are verified, and the remaining work is client implementation and external launch preparation under separate authorization.

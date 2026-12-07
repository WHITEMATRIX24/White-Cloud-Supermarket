# Phase 3.4 system integration report

Phase 3.4 remains in progress. Coordinated Batch 1 completion covers **A, B, C, D, E, F and J**. It exercises store setup and Staff enrollment, product publication, online checkout, assisted phone orders (Hosted SMS, Cash and Dynamic UPI with settlement/variance resolution), cross-channel concurrent contention, late-capture recovery & unrecoverable refund resolution, support and escalated credit-note resolution. Scenarios **G–I and K–N** remain for Batches 2–4, followed by final Android/audit gates in Batch 5. [Scenario-by-scenario tracker](phase-3-4-integration-tracker.md)

## Runtime and contracts

Customer and Staff use typed Flutter repositories against FastAPI `/v1`. Admin uses the authenticated Next.js gateway and an encrypted session held in shared Redis. The same backend applies ownership, role, store, MFA, expected revisions and idempotency. PostgreSQL remains authoritative for custody, ordering, payments and documents. The browser and Flutter clients refresh the relevant views after each handoff. Test-only fixture signals coordinate the order of operations while the clients submit the real business commands.

The regular Compose stack and Admin Redis overlay retain the development database and private object storage. The disposable `white-cloud-system` project uses separate PostgreSQL, Redis and S3-compatible storage. Its FastAPI, worker and Beat services use test configuration and deterministic adapters. The coordinated fixture runs in an isolated schema and shares the object store. The worker smoke checks use the migrated test schema and do not settle the fixture's business data. The public API accepted the configured loopback Customer origin and rejected an unapproved origin. [Windows CMD startup and test procedure](../runbooks/system-integration.md)

| Change | Contract and behavior |
| --- | --- |
| Catalogue discovery | Extended `GET /v1/catalogue` with literal `q` and `category_id`, preserving stable pagination and publication checks. Added `GET /v1/catalogue/categories` for the eligible category tree. |
| Customer profile | Added owner-only `GET` and `PUT /v1/customer/profile`. The editable field is `display_name`. Writes require the expected revision and an idempotency key. |
| Notifications | Added saved preference and customer-visible event reads at `/v1/customer/notification-preferences` and `/v1/customer/notifications`. The inbox returns event types and references. |
| Fiscal documents | Added owned order credit-note detail at `/v1/orders/{order_id}/credit-notes/{credit_id}`. The Customer viewer generates branded PDFs from persisted invoice and credit fields and exposes platform print and export. |
| Assisted & door payment visibility | Exposed `channel` (`APP` / `PHONE`) on `OrderSummary` (and Admin `Order board` projection) plus `door_payment` (`CASH` / `UPI`, `amount_paise`, `provider_reference`, `collected_at`) on `PaymentView` when collection reaches `PAID`. Synced OpenAPI snapshot and Admin contract projection cleanly. |
| Admin Redis session resilience | Hardened Admin `invalidate` and `currentSession` decryption (`apps/admin-web/src/features/operations/api/session.ts`) so rotated/unreadable prior Redis ciphertexts are evicted cleanly instead of returning HTTP `503`. |
| Schema | Revision `0023_customer_profile_details` adds nullable `display_name` and a positive `revision` defaulting to `1`. The predecessor upgrade preserved the synthetic existing Customer and the database still has 131 application tables. |

The OpenAPI snapshot has 232 operations across 211 paths. The Admin projection derives from that snapshot. [API integration guide](api-integration-guide.md) · [Security matrix](../architecture/security-and-permissions.md) · [Physical data dictionary](../database/master-data-dictionary.md)

## Reconciliation evidence

- A verified store readiness before activation, the approved staff grant, another-store denial, and Customer serviceability for the configured postcode.
- B linked the approved version across private evidence, independent review, receipt, lot verification, released custody and the visible listing. Customer read two available units, ₹49.00 selling price and ₹52.00 MRP from the API.
- C checked verified capture, firm inventory reservations and committed capacity before fulfilment. After delivery, Admin checked a one-unit stock deduction and zero inventory reconciliation issues. The issued invoice total matched the accepted and captured amount. Customer received the delivered state, transactional inbox and invoice for that same order, then produced PDF bytes.
- D traced Hosted SMS link delivery (`SENT` / `PAID`), pay-at-door Cash (variance `-100` settlement & independent Admin `VARIANCE_RESOLVED`, self-review `403`), and pay-at-door Dynamic UPI (server-verified QR, cash-fallback and cash-settlement exclusions) continuously across Staff, Customer (`channel=PHONE`, `door_payment`, `%PDF`, notifications, cross-customer `404`), and Admin browser (`Order board`, captures, attempts, task history, HTML print, variance resolution, zero reconciliation issues).
- E synchronized Customer (`+919810000002`, `APP`) and Staff (`+919810000001`, `PHONE`) across PostgreSQL row locks for final stock (`1` unit -> `201` vs `409 STOCK_UNAVAILABLE`), final capacity (`1` slot -> `201` vs `409 CAPACITY_UNAVAILABLE`), quote expiry recovery (`409 QUOTE_EXPIRED` -> fresh re-quote), and an 8-day Super Admin store closure with `sweep_orders` hold release and post-closure denial, followed by Admin capacity-window and inventory reconciliations (`issue_count = 0`).
- F drove Customer, Staff and Admin under a shared fixture clock across both late-capture outcomes: Outcome 1 expired `PENDING_PAYMENT -> PAYMENT_EXPIRED`, reacquired Gen 2 reservation (`1:EXPIRED`, `2:FIRM -> 2:CLOSED`) and capacity (`RELEASED`, `COMMITTED -> CONSUMED`) on late signed callback + duplicate replay (`1` capture), delivered via Staff and invoiced by Admin (`%PDF` verified); Outcome 2 exhausted stock before late callback (`PAYMENT_EXPIRED -> CANCELLED`, zero Staff pick task, `PAYMENT_CAPTURE_REVIEW` exception, duplicate callback idempotent), settled `RefundRequest` (`SETTLED`), and reconciled zero inventory issues.
- J continued on the delivered C order. The Manager exceeded a fixture limit of 400 paise and escalated a 500-paise adjustment. A separate Super Admin approved it. The fixture drove the normal refund processor with the deterministic local payment provider. Customer saw the Manager reply, resolved state, settled refund and matching credit note. The original invoice total stayed fixed. Both invoice and credit PDF bytes were verified.
- Existing regressions cover other inventory, payment, capacity, document and notification invariants. Scenarios G–I and K–N remain in subsequent batches. [Integration tracker](phase-3-4-integration-tracker.md)

## Verification

| Check | Result |
| --- | --- |
| Full backend regression | **202 passed, 0 failed, 0 skipped** (510.61s; includes all 4 checkout contention checks plus `channel` and `door_payment` contract assertions). |
| Backend lint and formatting | Ruff lint and formatting passed across modified backend modules and tests. |
| Database and contract | OpenAPI (`contracts/openapi/v1.json`) and Admin `contract:check` matched cleanly; migration head remains `0023_customer_profile_details`. |
| Shared cross-application suite | Customer, Staff, production Admin Chromium (`18046` + `3033`) and fixture passed together for A/B/C/J, D (`ASSISTED_E2E=true`), E (`SYSTEM_SCENARIO=E`) and F (`SYSTEM_SCENARIO=F`), each with `0` failed and `0` skipped. |
| Flutter automated regression | Customer **24 passed** and Staff **38 passed** (0 failed, 0 skipped). Both `flutter analyze` and `dart format` checks passed. |
| Flutter builds | Both web production builds and both JDK 17 Android debug builds passed. The Staff emulator APK was built for x86-64. |
| Android emulator | API 36. Customer and Staff cold activity launches passed. The final Customer rebuild could not replace the older installed debug APK after the emulator ran low on disk. |
| Admin automated regression | **9 passed, 0 failed, 0 skipped** (`contract.test.ts` including `channel` and rotated session key checks); `tsc --noEmit`, `oxlint` (`0` warnings/errors on modified files), `oxfmt --check`, `contract:check` and production `next build` passed. |
| Admin production browser regression | 2 passed, 0 failed, 0 skipped, including shared Redis sessions across independent Next.js processes and Manager and Super Admin acceptance. An initial run encountered an unavailable CDP browser. Restarting the isolated browser resolved it. |
| Real infrastructure | 1 worker and private-storage smoke test passed after the worker restart. Each of the six registrations executed twice and returned successfully. Beat dispatched periodic work, and storage denied unsigned reads. An authenticated Admin session read returned `200` before Redis interruption and `503` during it. |
| Branding | Asset and token verification passed, including 17 foreground pairs at a 4.5:1 contrast ratio or higher. Existing shared logo assets were used for the browser, Flutter clients and fiscal PDF. |

## Decisions and open checks

- The Customer cache keeps a single unfiltered first page of up to 48 public cards for 24 hours. It matches the API origin, Customer scope and store. Offline search filters those cached cards. The cold-start flow still needs a resolved authenticated store to display its snapshot. Checkout, payment and reservations require the API.
- The inbox loads up to 100 recent transactional events. Verified phone changes and promotional messaging require separate scope. The app reads saved notification preferences regardless of the configured delivery provider.
- Customer documents use the device's PDF printing and sharing infrastructure. Generated invoice and credit-note PDFs were verified through the network fixture. Device print dialogs, OS export interoperability and non-Latin PDF glyph rendering remain checks.
- Live payment, Dynamic UPI, SMS, certified provider settlement and production deployment depend on separate environment setup. Local verification used synthetic identities and deterministic adapters. iOS runtime requires macOS and Xcode.
- Follow-up security acceptance should include already-open revoked clients across all grant types, customer document and private evidence isolation under interruptions, Redis recovery and replay after ambiguous external responses. These are verification items for Phase 3.5 and the applicable Phase 3.4 acceptance gaps.
- The repository-wide Admin format check reports 165 files, including the generated OpenAPI projection. Its generator check passed. The eight Admin lint warnings come from starter components and parsing utilities. The build also reported toolchain deprecation warnings for the current Android Gradle and Kotlin versions.

The integration foundation is in local checkpoint `9873242`. The continuous support acceptance is in the subsequent local commit with subject `Verify continuous support and credit-note resolution`.

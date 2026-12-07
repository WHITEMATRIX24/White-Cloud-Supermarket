# White Cloud Supermarket coding agent handover

This document records the verified repository, database, contract, infrastructure and integration state at handover on branch `develop` after Codex credit exhaustion. No functional code changes were made and no test suites were executed during this read-only assessment; previously recorded test counts are cited from [Phase 3.4 integration report](../clients/phase-3-4-integration-report.md).

## Verified repository and baseline

| Item | Verified state | Evidence |
| --- | --- | --- |
| Repository root | `white-cloud-monorepo` on branch `develop` | Local Git repository (`main` at `9b18777`; no remote configured, no stashes) |
| Last verified commit | `ea7f14c` — `Verify continuous support and credit-note resolution` | Follows `9873242` (`Implement Phase 3.4 system integration checkpoint`) and `c354216` (`Complete Phase 3.3 Admin acceptance`) |
| Alembic migration head | `0023_customer_profile_details` | Verified on disk and via `alembic current` in both `white-cloud-api-1` and `white-cloud-system-api-test-1` |
| Physical PostgreSQL tables | 131 application tables (excluding `alembic_version`) | Verified in `white-cloud-db-1` and documented in [Master data dictionary](../database/master-data-dictionary.md) |
| OpenAPI contract | OpenAPI `3.1.0`, `0.1.0`: 232 operations across 211 paths, 324 schemas | Verified in [v1.json](../../contracts/openapi/v1.json) and [API integration guide](../clients/api-integration-guide.md) |
| Backend domains | 18 modules under `backend/app/modules/` | Reviews & Feedback remains absent/deferred per [ADR 0004](../adr/0004-mvp-reviews-deferred.md) |
| Branding package | Official master artwork and token/asset sync scripts intact | [packages/brand](../../packages/brand/tokens.json) and [Brand guidelines](../design/brand-guidelines.md) |

## Phase completion summary

| Phase | Status | Key checkpoint and references |
| --- | --- | --- |
| Phase 1 & Phase 2 | Complete locally | `1b8f344` (`0022_business_operations`), [Phase 2 final report](phase-2-final-report.md) |
| Phase 3.0 Shared branding | Complete locally | `51689f9`, [Phase 3.0 report](../design/phase-3-0-implementation-report.md) |
| Phase 3.1 Customer app | Complete locally | `5f7808a` + Phase 3.4 extensions in `9873242` and `ea7f14c`; [Customer report](../clients/customer-app-implementation-report.md) |
| Phase 3.2 Staff app | Complete locally | `abca5aa` + Phase 3.4 wire sync in `9873242`; [Staff report](../clients/staff-app-implementation-report.md) |
| Phase 3.3 Admin web | Complete locally | `c354216`, [Admin report](../clients/admin-web-implementation-report.md) |
| Phase 3.4 System integration | In progress | `9873242` & `ea7f14c`; [Integration tracker](../clients/phase-3-4-integration-tracker.md) |

### Documented test baseline (from `ea7f14c`, not re-executed here)

- Backend full regression: 198 passed, 0 failed, 0 skipped (prior to the 4 targeted contention tests).
- Backend targeted checkout contention (`test_commerce_foundation.py`): 4 passed, 0 failed (`test_online_and_assisted_compete_for_the_same_final_stock`, `test_online_and_assisted_reject_an_expired_lot`, `test_online_and_assisted_compete_for_the_same_final_capacity`, `test_online_and_assisted_reconcile_a_concurrent_store_closure`).
- Customer Flutter regression: 24 passed (unit/widget across 6 test files); plus coordinated `SYSTEM_E2E` wire test (`tool/customer_api_live_test.dart`).
- Staff Flutter regression: 38 passed (unit/widget across 14 test files); plus 5 local operational wire tests (`tool/staff_operational_live_test.dart`) and coordinated `SYSTEM_E2E` wire test.
- Admin Web: 8 unit/contract tests (`src/features/operations/api/contract.test.ts` verified on disk); 2 production Chromium browser tests (`scripts/admin-browser-check.ts`); 1 coordinated `SYSTEM_E2E` browser test (`scripts/system-order-check.ts`).
- Infrastructure smoke check: `backend/tests/system_services_check.py` (private S3 check, 6 Beat tasks executed twice, Redis outage `200` -> `503` check).

## Uncommitted and unfinished Codex changes

Do **not** discard the working-tree edits left on `develop`:

1. **Unfinished Scenario D fixture backend (`backend/tests/staff_operational_live_fixture.py`, modified/unstaged)**
   - Adds `AcceptanceUpi` (`create_fixed_qr`, `lookup_qr_capture`) implementing `DynamicUpiProvider`.
   - Adds `WHITE_CLOUD_ASSISTED_E2E=true` mode (requires `WHITE_CLOUD_SYSTEM_E2E=true`), overriding `upi.get_dynamic_upi_provider` and enabling `settings.assisted_sms_local_enabled`.
   - Adds test-coordination endpoints:
     - `POST /__assisted_test__/{mode}/placed/{reference}` for `mode` in `{"hosted", "cash", "upi"}` (runs `deliver_payment_links` twice via `LocalHostedProvider` and `LocalPaymentLinkSender` when `mode == "hosted"`).
     - `GET /__assisted_test__/orders` returning tracked assisted order state, store, rider ID, and cross-client `observed` completion (`customer` and `admin`).
     - `POST /__assisted_test__/{mode}/observed/{client}` for `customer` or `admin`.
     - `POST /__assisted_test__/upi/{session}/captured` to mark a fixed Dynamic UPI QR session as captured.
   - **Gap found**: No client test script (`apps/staff-app/tool/staff_operational_live_test.dart`, `apps/customer-app/tool/customer_api_live_test.dart`, or `apps/admin-web/scripts/system-order-check.ts`) calls `/__assisted_test__/*` or reads `ASSISTED_E2E` yet.

2. **Tooling and ignore artifacts (unstaged / untracked)**
   - `apps/customer-app/.gitignore` (modified): ignores `.widget_preview/`.
   - `apps/customer-app/devtools_options.yaml` (untracked): default empty DevTools extension config.
   - `apps/staff-app/devtools_options.yaml` (untracked): default empty DevTools extension config.
   - `packages/brand/pubspec.lock` (untracked): generated Dart package lockfile for `white_cloud_brand`.

## Docker and runtime state at handover

- **Development stack (`white-cloud`)**: Running (`db`, `redis` on `127.0.0.1:6379`, `minio` on `127.0.0.1:9000-9001`, `api` on `127.0.0.1:8000`, `worker`, `beat`) with named volumes `white-cloud_postgres_data` and `white-cloud_minio_data`. **Never delete these volumes.**
- **Disposable Phase 3.4 stack (`white-cloud-system`)**: Currently running (`db-test`, `redis-test` on `127.0.0.1:16391`, `storage-test`, `api-test` on `127.0.0.1:18045`, `worker-test`, `beat-test`).
- **Additional Docker containers**: Earlier `white-cloud-phase34-*` test DB/Redis containers are up, plus exited historical test containers (`white-cloud-tests-*`, `white-cloud-staff-*`, `white-cloud-customer-*`, etc.).
- **Host loopback ports listening**: `6379`, `8000`, `9000`, `9001`, `9333` (isolated Chrome CDP), `16391`, `18045`, and `3000`. Note that the `18046` fixture server and `3033` Admin production instance are not currently listening and must be launched per [Windows CMD system integration runbook](../runbooks/system-integration.md) when executing coordinated tests.

## Phase 3.4 integration coverage and remaining scenarios

- **Verified continuously across clients**: **A, B, C, D, E, F, J** (Batch 1 complete).
- **Remaining scenarios**: **G, H, I** (Batch 2), **K, L** (Batch 3), **M, N** (Batch 4), followed by Batch 5 Android emulator, Admin debt & cross-domain reconciliations.

| ID | Scenario | Verified baseline | Remaining cross-client acceptance work |
| --- | --- | --- | --- |
| D | Assisted checkout | Staff wire covers pay-at-door cash; backend covers hosted SMS and Dynamic UPI; `staff_operational_live_fixture.py` has unstaged `WHITE_CLOUD_ASSISTED_E2E` scaffold | Wire Staff Call-desk/Rider, Customer and Admin checks across hosted SMS, cash and Dynamic UPI orders including cash settlement and variance review |
| E | Concurrent checkout | 4 PostgreSQL contention tests pass at API level | Observe shared stock/capacity/expiry/closure contention outcomes across Customer, Staff and Admin |
| F | Late capture | Backend regression covers reacquisition and refund | Verify same-order Customer, Staff and Admin observations under late capture |
| G | Shortage and partial refund | Backend regression covers shortage, delivery, adjusted invoice and refund | Verify continuous Picker, Manager and Customer flow |
| H | Recall and safety hold | Backend and Staff wire verify quarantine, allocation block and physical unpick | Verify continuous dispatch denial, Customer financial outcome and Admin exception history |
| I | Failed delivery and return | Staff wire covers failed delivery, reattempt and blocked return receipt/disposition/closure | Verify full same-order sequence including independent disposition, refund/financial closure and Customer/Admin views |
| K | Offline synchronization | Staff encrypted evidence/draft queue and Customer bounded cache tested | Verify physical/app restart, interrupted upload and signed-out isolation in continuous flow |
| L | Revocation and authorization | Customer ownership, Receiver scope and Admin MFA tested | Demonstrate live open-session denial across all three apps and every grant class in one scenario |
| M | Background work | All 6 Beat tasks and worker restart smoke-tested on empty/smoke schema | Exercise full jobs, dead-letter queue and audited replay on a populated dataset |
| N | Controlled interruptions | Authenticated Admin read (`200` -> `503` on Redis stop) and worker/storage recovery verified | Execute coordinated matrix for client response loss, S3 interruption and payment adapter failures |

## Exact next implementation task

Continue Phase 3.4 by completing **Scenario D (Assisted checkout)** using the unfinished `WHITE_CLOUD_ASSISTED_E2E` changes in `backend/tests/staff_operational_live_fixture.py`:

1. Inspect and finish any needed safeguards in `backend/tests/staff_operational_live_fixture.py` (for example, cash settlement / variance review and payment/link verification hooks if required by the three-client trace) without modifying or weakening backend domain invariants.
2. Add the Scenario D coordinated test path (gated by `ASSISTED_E2E` / `SYSTEM_E2E` so existing A/B/C/J `SYSTEM_E2E` runs remain intact) across:
   - `apps/staff-app/tool/staff_operational_live_test.dart`: Call-desk Agent places three assisted orders (hosted SMS link, cash at door, and pay-at-door Dynamic UPI), Rider/Picker fulfil and collect cash & Dynamic UPI (`startUpi` + `verifyUpi` after `/__assisted_test__/upi/{session}/captured`), and Manager records cash settlement/variance review.
   - `apps/customer-app/tool/customer_api_live_test.dart`: Customer observes the three placed `PHONE` orders, completes/observes hosted payment capture and order/payment/invoice views, and signals `/__assisted_test__/{mode}/observed/customer`.
   - `apps/admin-web/scripts/system-order-check.ts`: Admin browser observes the assisted orders, payment reconciliation/link states, cash settlement and variance review, and signals `/__assisted_test__/{mode}/observed/admin`.
3. Verify Scenario D end-to-end against the disposable `white-cloud-system` Compose stack (`docker-compose.test.yml` + `docker-compose.system-test.yml` + `docker-compose.admin-test.yml`), re-verify existing A/B/C/J and unit/regression suites, update [Integration tracker](../clients/phase-3-4-integration-tracker.md), [Integration report](../clients/phase-3-4-integration-report.md), and [System integration runbook](../runbooks/system-integration.md), and commit cleanly once verified.

## Mandatory operational constraints

- Never delete development Docker volumes (`white-cloud_postgres_data`, `white-cloud_minio_data`) or alter existing migration files (`0001`–`0023`).
- Use the disposable `white-cloud-system` Compose project (or isolated `docker-compose.test.yml` projects) for destructive or fixture tests.
- Keep Customer Flutter, Staff Flutter and Admin Web strictly compatible with the single FastAPI `/v1` contract and PostgreSQL transactional invariants (`physical = sellable + picked + blocked`, append-only movements, separate state machines, backend RBAC + store scope, idempotency, maker-checker separation).
- Never enable live SMS, live payment merchants or production deployment; never expose `.env` / `.env.local` secrets; never push to a remote repository.
- Provide Windows Command Prompt (`cmd.exe`) compatible startup/test commands in documentation and note JDK 17 requirement for Android builds.

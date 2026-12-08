# White Cloud Supermarket coding agent handover

## Current sign-off checkpoint

Phase 3.4.1 is the current implementation priority. Preserve the existing security checkpoint and unstaged Phase 3.5 work while completing the redesign and owner review. [UI/UX redesign tracker](../design/ui-ux-redesign-tracker.md)

Phase 3.4 passed local integration acceptance on `develop`. Batch 4 is `18498b4`. Batch 5 checkpoint `95171515df5fe3a8c53c4fe57485338b4d069a1d` records the final regression, Android and reconciliation results. Phase 3.5 follows the [security, performance and recovery tracker](phase-3-5-security-performance-tracker.md). Scenario M used the populated database shared with Celery worker and Beat. Scenario N maps its original eleven requirements explicitly. The checked OpenAPI snapshot has 232 operations, 211 paths and 325 schemas. [Acceptance traceability](../clients/phase-3-4-acceptance-traceability.md) · [Current integration report](../clients/phase-3-4-integration-report.md)

## Historical handover

This document records the verified repository, database, contract, infrastructure and integration state at handover on branch `develop` after Codex credit exhaustion. No functional code changes were made and no test suites were executed during this read-only assessment; previously recorded test counts are cited from [Phase 3.4 integration report](../clients/phase-3-4-integration-report.md).

## Verified repository and baseline

| Item | Verified state | Evidence |
| --- | --- | --- |
| Repository root | `white-cloud-monorepo` on branch `develop` | Local Git repository (`main` at `9b18777`; no remote configured, no stashes) |
| Last verified commit | `244f321` — `Complete Phase 3.4 Batch 2 scenarios G, H and I` (with Batch 3 Scenarios K and L plus Customer cold-start cache fix verified on `develop`) | Follows `e2eef2c`, `ea7f14c`, `9873242` and `c354216` |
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

- **Verified continuously across clients**: **A, B, C, D, E, F, G, H, I, J, K, L** (Batches 1, 2 and 3 complete).
- **Remaining scenarios**: **M, N** (Batch 4), followed by Batch 5 Android emulator, Admin debt & cross-domain reconciliations.

| ID | Scenario | Verified baseline | Remaining cross-client acceptance work |
| --- | --- | --- | --- |
| D | Assisted checkout | Verified continuously across Staff, Customer and Admin (Hosted SMS, Cash `-100` variance, Dynamic UPI) | Complete in Batch 1 |
| E | Concurrent checkout | Verified continuously across Customer, Staff and Admin (stock/capacity contention, quote expiry, store closure) | Complete in Batch 1 |
| F | Late capture | Verified continuously across Customer, Staff and Admin (Gen 2 recovery + unrecoverable refund outcomes) | Complete in Batch 1 |
| G | Shortage and partial refund | Verified continuously across Customer, Staff and Admin (G1 partial adjustment/delivery/partial refund + G2 full cancellation/capacity release/refund) | Complete in Batch 2 |
| H | Recall and safety hold | Verified continuously across Customer, Staff and Admin (`RECALL`, dispatch/scan denials, `SAFETY_HOLD` unpick, cancellations & refunds) | Complete in Batch 2 |
| I | Failed delivery and return | Verified continuously across Customer, Staff and Admin (I1 reattempt/refusal/`KEEP_BLOCKED`/support refund + I2 unpaid `SELLABLE` restock/`VOIDED` collection) | Complete in Batch 2 |
| K | Offline synchronization | Verified continuously across Customer (cold-start store cache, offline bounds, sign-out eviction, `11` refresh), Staff (AES-GCM photo + draft + count replay across 3 restarts & dropped `200`/`201` responses, self-review/decision `403`) and Admin (count review, `-1` adjustment approval, `issue_count=0`) | Complete in Batch 3 |
| L | Revocation and authorization | Verified continuously across Customer, Staff (`manager`, `receiver`, `picker_packer`, `rider`, `call_desk_agent`) and Admin (`manager`, `super1`, `super2`, `409 LAST_EFFECTIVE_SUPER_ADMIN`) with immediate open-session `401` eviction + Edge `/login` redirect | Complete in Batch 3 |
| M | Background work | All 6 Beat tasks and worker restart smoke-tested on empty/smoke schema | Exercise full jobs, dead-letter queue and audited replay on a populated dataset |
| N | Controlled interruptions | Authenticated Admin read (`200` -> `503` on Redis stop) and worker/storage recovery verified | Execute coordinated matrix for client response loss, S3 interruption and payment adapter failures |

## Exact next implementation task

Continue Phase 3.4 with **Batch 4: Scenarios M (Celery Worker + Beat background processing, dead-letter & audited replay on a populated schema/Redis) and N (Controlled fault-injection matrix N1–N11)** across the disposable `white-cloud-system` stack.

## Mandatory operational constraints

- Never delete development Docker volumes (`white-cloud_postgres_data`, `white-cloud_minio_data`) or alter existing migration files (`0001`–`0023`).
- Use the disposable `white-cloud-system` Compose project (or isolated `docker-compose.test.yml` projects) for destructive or fixture tests.
- Keep Customer Flutter, Staff Flutter and Admin Web strictly compatible with the single FastAPI `/v1` contract and PostgreSQL transactional invariants (`physical = sellable + picked + blocked`, append-only movements, separate state machines, backend RBAC + store scope, idempotency, maker-checker separation).
- Never enable live SMS, live payment merchants or production deployment; never expose `.env` / `.env.local` secrets; never push to a remote repository.
- Provide Windows Command Prompt (`cmd.exe`) compatible startup/test commands in documentation and note JDK 17 requirement for Android builds.

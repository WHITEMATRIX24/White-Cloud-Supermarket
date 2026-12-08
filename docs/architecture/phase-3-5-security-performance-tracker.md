# Phase 3.5 security, performance, backup and recovery

Phase 3.4 closed locally at `95171515df5fe3a8c53c4fe57485338b4d069a1d` on `develop`. The current implementation evidence is in the [Phase 3.4 acceptance traceability](../clients/phase-3-4-acceptance-traceability.md) and [verification report](../clients/phase-3-4-integration-report.md).

| Batch | State | Acceptance evidence required |
| --- | --- | --- |
| 1. Application security | In progress | STRIDE review, endpoint coverage, auth and financial checks, provider isolation, dependency and secret audits, and targeted regressions. See the [security findings](../security/security-findings.md). |
| 2. Performance | Pending Batch 1 | Reproducible synthetic dataset, isolated representative loads, latency and resource baselines, correctness under contention, measured database or client changes, and benchmark report. |
| 3. Backup and restoration | Pending Batch 2 | Timestamped PostgreSQL and private object backup with integrity checks, fresh-target restore, recovery duration, evidence reconciliation, and financial replay verification. |
| 4. Observability and resilience | Pending Batch 3 | Privacy-safe logs and internal metrics, readiness policy, controlled local service interruptions, and deployment configuration review. |
| 5. Final acceptance | Pending Batch 4 | Full backend, Flutter and Admin regression, A–N coordinated modes, brand checks, financial and inventory reconciliation, and final evidence report. |

Each batch requires verified evidence and a local checkpoint before advancing. Keep tests on disposable synthetic systems. Preserve operator changes, historical migrations and development data. Live providers and public deployment are outside this phase.

## Batch 1 verification to date

- Reviewed the 232 OpenAPI operations for documented credential boundaries and mapped route groups to backend coverage. The [authorization coverage matrix](../security/authorization-coverage.md) records the 216 bearer and 16 other credential or public operations.
- Completed isolated backend security and financial regression on the baseline with 139 passed. After adding API validation and request bounds, the targeted follow-up passed 21 tests, including auth, ingestion, staff lifecycle and fixture isolation. Backend Ruff lint and formatting passed.
- Admin passed 10 unit and contract tests, two production browser tests including shared Redis sessions, TypeScript, the allowlist projection check, a production build and lint/format on changed files. The browser serves a fresh script nonce with `private, no-store`. A repeat run started before the test API became ready and failed on connection. A rerun after API readiness passed both tests.
- Customer passed 26 tests and Staff passed 38. Both analyzers found zero issues. Phase 3.4 Android evidence is linked above. No new iOS runtime evidence was collected.
- Scanned the installed Python dependency set, the Admin and Flutter lockfiles and reachable Git history. Complete image and platform triage, remaining authorization review and release-configuration verification before Batch 1 acceptance.

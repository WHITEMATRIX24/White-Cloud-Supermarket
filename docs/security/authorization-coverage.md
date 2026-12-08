# API authorization coverage

The checked OpenAPI snapshot lists 232 operations. Of those, 216 declare an HTTP Bearer credential and 16 use public or separate credential boundaries. Counts below are from `contracts/openapi/v1.json`. A bearer declaration establishes the documented authentication layer. Ownership, permission and store checks require backend assertions. The suites below give representative coverage across operation groups.

| OpenAPI operation group | Total / bearer | Boundary reviewed | Evidence source |
| --- | ---: | --- | --- |
| Health, platform discovery, Customer catalogue | 6 / 0 | Health status and published, store-scoped discovery | Readiness, serviceability and publication suites |
| Customer authentication | 5 / 2 | OTP challenge/confirm, refresh token, bearer for identity/logout | `test_customer_otp.py` |
| Staff authentication | 5 / 2 | Enrollment offer, password and role MFA, opaque refresh, bearer for identity/logout | `test_staff_auth.py`, `test_admin_staff_lifecycle.py` |
| Customer addresses and profile | 10 / 10 | Customer identity and address ownership | Delivery foundation and profile suites |
| Commerce | 18 / 18 | Customer ownership of cart, quote, order and payment initiation. Transaction and revision checks | `test_commerce_foundation.py` |
| Assisted orders | 10 / 10 | Store grant, exact phone lookup, session owner, consent and expiry | Commerce tests and integration D/E |
| Payments and reconciliation | 10 / 9 | Customer payment ownership and store-scoped staff authority. Provider callbacks use their signature boundary | Commerce and business operations tests and integration F/N |
| Customer support and invoicing | 25 / 25 | Customer ownership, staff store scope, separately authorized document issue and refund decisions | Business operations tests and integration G/J/L |
| Platform and Staff administration, audit | 21 / 21 | Global permissions and staff MFA. Last effective Super Admin and audit controls | Admin platform, staff lifecycle and identity tests and Admin browser suite |
| Admin dashboard, decision history and reports | 3 / 3 | Store-scoped operation grants and private printable views | Admin browser suite |
| Catalogue review, untagged catalogue reference, and product media | 16 / 14 | Maker-checker for decisions, store-scoped reference and media mutations, publication rules for public media | Publication and business operations tests |
| Private evidence and product ingestion | 17 / 17 | Store and evidence-purpose checks, uploaded object association and scoped replay | `test_ingestion.py` and integration K/N |
| Stock receiving and inventory integrity | 24 / 24 | Store-scoped custody actions, maker-checker and adjustment review | Receiving and inventory integrity suites |
| Fulfilment, delivery, delivery operations and cash settlements | 53 / 53 | Assigned Picker or Rider and eligible Manager scope. Independent cash variance review | Fulfilment and delivery suites and integration C/D/H/I |
| Notifications | 9 / 8 | Customer-owned preferences/inbox, scoped staff reads and replay, provider-authenticated callback | Notifications suite and integration M/N |

The Admin gateway checks a narrower allowlist generated from the API contract. FastAPI independently checks role, workspace and resource association. See the [security and permissions matrix](../architecture/security-and-permissions.md) and [Phase 3.4 traceability](../clients/phase-3-4-acceptance-traceability.md) for coordinated access and revocation assertions. Per-operation negative assertions remain a Batch 1 review item where representative coverage is insufficient.

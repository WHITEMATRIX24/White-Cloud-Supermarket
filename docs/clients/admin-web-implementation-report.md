# Phase 3.3 Admin Web implementation report

Phase 3.3 passed its local internal acceptance gate. This final verification follows the Admin operational checkpoint `81af48b` on `develop`. The completed work runs through the existing Next.js app and FastAPI backend. Customer and Staff wire tests exercised the final shared backend. [Admin specification](admin-web-specification.md)

## Implemented workspaces

| Area | Final implementation |
| --- | --- |
| Role-based navigation | Managers use Overview, Orders, Catalogue, Inventory, Fulfilment, Delivery, Support, Payments & documents, Payment reconciliation, Delivery planning, Notifications, Operational decisions, Reports and Account. Super Admins also use Platform, Staff access, Tax configuration and Audit history. |
| Staff | Search the Staff directory, provision a store-scoped role, issue or reset one-time enrollment, activate or deactivate accounts, assign and revoke grants, revoke existing sessions, and review MFA enrollment status and administrative history. |
| Store lifecycle | New Admin stores start inactive. Activation validates the legal entity, the postcode and fee coverage, operating hours, and a valid capacity policy. Deactivation checks outstanding orders, pickups, deliveries, returns, custody and capacity commitments, unsettled Rider cash, unresolved refunds, and inventory exceptions. The command records the reason and uses the commerce store lock. |
| Payments | Filter and page through attempts and refunds. Inspect verified captures, late or duplicate outcomes, provider reconciliation, refund processing and captured, refunded, pending, reserved-for-review and refundable amounts. Provider checks use the configured adapter and the existing capture deduplication and authentication boundary. Support escalation respects Manager financial limits and independent Super Admin approval. |
| Historical decisions | Separate paginated views cover product data, product authenticity, lot decisions, immutable versions, listing enablement, prices and inventory actions. Views show applicable actors, dates, reasons, previous references and scoped evidence. |
| Forms | Store, staff and catalogue lookups use authorized records. Defined object and array shapes, including weekly hours, render as structured fields. Conflicts reload the current record and require fresh confirmation. An uncertain response retains the exact payload and original idempotency key in the confirmation dialog. |
| Operational reports | Eight protected print views cover orders, current inventory, stock exceptions, expiry, cash settlements, failed delivery attempts, reconciliation and payments/refunds. They use server values, documented store-local dates, generation time and the White Cloud document mark. Private fiscal documents continue through the existing invoice and credit-note renderers. |
| Notifications | The template register, per-state outbox tabs, dead-letter details, safe provider attempt history and controlled verified-unsent replay remain available. Operators can confirm replay outcomes without accessing OTP values or provider credentials. |

## API and data

The final FastAPI contract has **226 operations across 206 paths**, up from 208 across 190. Eighteen operations were added.

| Prefix | Added operations |
| --- | --- |
| `/v1/admin/staff` | POST directory provisioning. GET account history. POST account status, credential reset, session revocation, and individual role revocation. |
| `/v1/staff/auth` | POST `/enrollment` for single-use Staff credential enrollment. |
| `/v1/admin/platform/stores/{target_store_id}` | GET and POST `/lifecycle` and GET `/lifecycle/history`. |
| `/v1/manager/stores/{store_id}/payment-reconciliation` | GET `/attempts`, `/attempts/{attempt_id}`, `/refunds` and `/refunds/{refund_id}`. POST `/attempts/{attempt_id}/check`. |
| `/v1/manager/stores/{store_id}` | GET `/history/{kind}`, `/reports/{kind}/print` and `/staff-options/{kind}`. |

The existing Staff list gained search. Store role grants require an audited reason. Catalogue reference reads gained scoped version and SKU choices. Notification views gained replay count and timing. Store creation now stages configuration with an inactive record. Existing customer payment and Staff authentication paths retain their wire contracts. [OpenAPI snapshot](../../contracts/openapi/v1.json) · [Integration guide](api-integration-guide.md)

PostgreSQL remains at `0022_business_operations` with **131 application tables**. A clean migration and the `0021_notification_outbox` to head upgrade passed. Alembic reported no new upgrade operations. The enrollment workflow reuses the credential record until the one-time code is redeemed, so the implementation required no schema migration.

## Shared sessions and Staff access

Admin session records are stored in shared Redis with an eight-hour maximum TTL. The opaque browser cookie is HttpOnly and SameSite=Strict and uses Secure on HTTPS. Redis keys hash the cookie identifier. AES-256-GCM encrypts the server-side tokens and binds each record to its Redis key. Each privileged request asks FastAPI for current identity and grants. Exact-origin validation and fetch metadata guard mutations. [Admin session ADR](../adr/0006-admin-shared-sessions.md) · [Security and permissions](../architecture/security-and-permissions.md)

Refresh rotation claims the stored record atomically, replacing it with a temporary marker that contains no old token. A second process waits for its result. An uncertain or interrupted rotation requires a new sign-in. Logout removes shared state and revokes the upstream Staff session when available. Browser access revocation follows current FastAPI permissions on the next protected request.

Browser provisioning is limited to known store-scoped Staff roles. The Super Admin issues a 15-minute single-use enrollment code and supplies it through an approved private channel. The staff member sets the password, and initial MFA setup is revealed only to the staff member completing enrollment. Protected administration endpoints record actions and reasons. Credential reset, account deactivation, and grant revocation terminate existing sessions. The last effective Super Admin guard is serialized in PostgreSQL.

## Production browser acceptance

Two Chromium tests ran against the production Next.js build and an isolated FastAPI fixture using PostgreSQL and Redis. Both Manager and Super Admin use real Staff MFA identities. Gateway assertions exercise real access checks and operations. Receiver-created fixtures, signed provider events, evidence byte storage and worker runs use deterministic local setup. The second independent Admin server provides a separate process for the shared-session checks.

| Scenario | Evidence |
| --- | --- |
| A. Platform setup | Super Admin created the legal entity, area and store, configured postcode coverage, fee, operating schedule and capacity, and activated the store. Exact replay returned the same entity. A changed payload with the same key conflicted. Audit correlated the write. |
| B. Product approval | Manager independently approved a Receiver draft, verified product and lot, released the lot, priced and published the product. The maker's own approval was denied. |
| C. Inventory | Manager reviewed a Receiver count and independently authorized the adjustment. The Receiver submitted the adjustment through the Staff API. Stock fell by one unit and reconciliation found zero issues. |
| D. Order monitoring | The order board and scoped detail showed real orders with accepted quote, confirmed history, firm stock, committed capacity, paid status and queued picking. |
| E. Financial operations | The Manager issued the delivery-backed invoice and authorized a within-limit partial refund. The test provider confirmed money movement before credit issuance. Protected branded documents rendered. |
| F. Delivery exception | Manager authorized a reattempt with the original order status and custody count preserved. Assignment history retained the failed attempt, reason and bag scans. |
| G. Cash settlement | Manager recorded a variance and was denied self-review. Super Admin reviewed it independently. Order and reviewer references remained intact. |
| H. Security | Verified assigned-store switching, denial of foreign stores and forbidden routes, CSRF protection, MFA, maker-checker, and refund authority limits. |
| I. Staff lifecycle | Super Admin provisioned a store Manager. The browser redeemed the invite and displayed initial authenticator enrollment. Real Staff and Admin sessions lost access on grant revocation. A new session lost access on deactivation. The used enrollment code could not be reused. |
| J. Store lifecycle | Verified safe deactivation and validated reactivation. Attempted deactivation of the primary store with a failed delivery and open work returned 409. The store's transition history remained visible. |
| K. Private evidence | Chromium rendered the scoped product and lot evidence images. A foreign store returned 403. Asking for the same evidence from another authorized store returned 404. |
| L. Refund escalation | The Manager was denied over-limit authority and escalated the case. Super Admin independently authorized the 500-paise refund, the test provider confirmed it, and the applicable credit note issued. |
| M. Payment reconciliation | Filtered for a provider link mismatch, ran the authorized local provider check, reviewed the persisted reconciliation result, and inspected a provider-confirmed refund attempt. |
| N. Notification replay | A failed deterministic notification reached the dead-letter queue. Super Admin replayed it after verifying it was unsent. Two worker runs produced one logical submission and the original failed attempt remained visible. |
| O. Network interruption | Intercepted the browser response after the actual server committed the area. The confirmation dialog repeated the same idempotency key and identical body. Exactly one area exists. |
| P. Revision conflict | Opened a real browser form, applied an intervening store change, submitted the stale confirmation and viewed the updated state before confirming the new decision. Keyboard traversal and the expected-status form label were exercised. |
| Q. Shared sessions | Restored one cookie through a separate production instance. Six concurrent requests across both instances survived coordinated rotation. Logout and Redis TTL expiry denied subsequent recovery. Staff grant and account revocation denied further Admin restoration. |

The browser suite also checked desktop and mobile navigation, the central brand logo, all eight protected report routes, immutable document branding, and condition-specific error handling. The brand asset and token drift checks passed with 17 foreground pairs at 4.5:1 or better.

## Final regression results

| Check | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Admin unit and form contract tests | 8 | 0 | 0 |
| Admin production Chromium tests | 2 | 0 | 0 |
| Isolated Admin API fixture | 1 | 0 | 0 |
| Final backend regression against isolated PostgreSQL and Redis | 198 | 0 | 0 |
| Customer Flutter | 23 | 0 | 0 |
| Staff Flutter | 38 | 0 | 0 |
| Customer Flutter wire verification | 1 | 0 | 0 |
| Staff Flutter wire verification | 6 | 0 | 0 |
| Isolated Customer and Staff wire API fixtures | 3 | 0 | 0 |

TypeScript, Next.js production build, Admin contract projection, backend Ruff lint and formatting, both Flutter analysis runs, OpenAPI and the Alembic checks passed. The full backend run reported 183 Starlette and Alembic deprecation warnings. Admin lint produced 8 unchanged starter warnings. The project-wide Admin formatter still flags 164 unchanged files. The changed Admin application files passed their formatting check.

## Operating decisions and technical debt

- Staff MFA setup uses the existing TOTP model. Cross-store role commands address an explicit grant and current assignment. The first Super Admin remains a trusted operator bootstrap.
- Configure both Admin instances with the same authenticated Redis service and encryption key. A Redis outage fails closed. Redis data loss ends existing Admin sessions. The local exercise used one isolated Redis service with two Admin processes. HTTPS deployments require authenticated TLS to the session store. [Local and deployment runbook](../runbooks/admin-web.md)
- Inventory reports are current snapshots. Dated reports cap output at 500 records and disclose truncation. The payment report groups refunds with captures in the selected reporting dates. A few technical fields with no declared subfields still accept JSON. Existing result IDs remain visible in detail views.
- Live merchants, messaging credentials and callbacks, approved fiscal settings and any production object storage must be configured separately. The local gate used deterministic providers and test identities.

The final local Git checkpoint is named `Complete Phase 3.3 Admin acceptance`. [Phase 3 progress](phase-3-progress.md)

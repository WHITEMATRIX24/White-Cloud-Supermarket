# Phase 3.3 Admin Web implementation report

The local Admin application supports MFA-verified Manager and Super Admin sessions, assigned-store operations and platform administration. It replaces the starter's sample data, routes and branding. The work began at Staff checkpoint `abca5aa` on `develop`. The local checkpoint is named `Implement Phase 3.3 Admin operational workspaces`. [Admin specification](admin-web-specification.md)

## Navigation

- **Manager** has Overview, Orders, Catalogue, Inventory, Fulfilment, Delivery, Support, Payments & documents, Delivery planning, Notifications, and Account.
- **Super Admin** has those operational workspaces plus Platform, Staff access, Tax configuration, and Audit history. Configuration and replay forms inside shared workspaces also use the Super Admin scope.
- The branded login and MFA screens, sidebar, account, loading states, favicon, and metadata use Phase 3.0 assets. Invoice and credit-note print views use the shared official document mark. The browser loaded the central horizontal logo and exercised desktop and mobile viewports. Token and artwork drift checks passed with 17 configured contrast pairs meeting 4.5:1. [Brand guidelines](../design/brand-guidelines.md)

## Integration and contracts

The dashboard summarizes authorized data in FastAPI. The Next.js gateway restores a verified Staff session, forwards only allowlisted OpenAPI operations, checks the selected store and mutation origin, and leaves the final authorization and decision rules in FastAPI. Browser cookies carry an opaque session identifier with HttpOnly and SameSite=Strict. HTTPS origins also use Secure. Staff tokens and MFA verification data stay on the server. Refresh rotation is coordinated per session. Private documents and evidence use non-cacheable responses. The print gateway restricts HTML to the two explicit document operations and applies a sandboxed content security policy.

| Added contract group | Scope and behavior |
| --- | --- |
| Platform, identity and audit | List and create legal entities, stores, service areas and store coverage. List staff with role assignments and MFA enrollment status. Add audited role assignments. Browse filtered, cursor-based audit history and correlation identifiers. |
| Dashboard and order detail | Store-date aggregates and exact order lookups with quote reference, reservation generations, stock allocations, capacity history, and order lifecycle. Order-board filters use bounded exact references and declared statuses. |
| Catalogue and media | Store-scoped categories, suppliers and tax classifications, immutable version references, visible SKU barcodes, and version-specific media. The existing review endpoint supplies the additional product details. |
| Delivery and cash | Scoped assignment, dispatch and proof history without OTP data, plus settlement detail and independent variance review metadata. |
| Fiscal documents | Issued invoice and credit-note registers, details and printable HTML. Credit-note details include refund and invoice references and the issued line amounts. |
| Notifications | Store-scoped outbox records and safe attempt history by event, plus a Super Admin template register. Existing outbox reads still default to dead letters. |

The OpenAPI snapshot contains **208 operations on 190 paths**, up from 182 on 171. It adds 26 operations and preserves existing paths and methods. Alembic remains at `0022_business_operations` with 131 application tables, plus the migration tracking table. The schema comparison found no new upgrade operations. [OpenAPI snapshot](../../contracts/openapi/v1.json) · [API integration guide](api-integration-guide.md)

## Browser acceptance

Two Chromium tests exercise the Next.js production server using real Manager and Super Admin Staff MFA sessions. The disposable fixture uses actual PostgreSQL and Redis, isolated Staff identities and local payment and delivery adapters. Some prerequisites, such as the Receiver-originated draft and the packed delivery, are created by backend setup. Scenario commands and reads use the authenticated Admin gateway unless indicated below.

| Scenario | Verified result |
| --- | --- |
| A. Platform | Super Admin created a legal entity, store, service area and postcode coverage, then configured hours, a delivery fee and capacity. Exact replay returned the same record. A changed payload with the original key conflicted. The request appeared in audit history. |
| B. Product approval | The Manager independently approved a Receiver draft, verified the product and lot, released stock, set a price and enabled publication. The same Manager could not approve a version they authored. |
| C. Inventory | The Manager reviewed a Receiver count. The Receiver submitted the adjustment through the Staff API. Manager authorization changed physical stock by one unit, then reconciliation reported no issue. |
| D. Order monitoring | The board included a real test order with its confirmed history, accepted quote reference, firm stock, committed capacity, paid status and queued picking. |
| E. Finance | The Manager issued an invoice after verified delivery and authorized a refund within the configured cap. The local worker confirmed the refund. The Admin read the resulting credit note and checked the protected branded documents. |
| F. Delivery exception | The Manager authorized a reattempt. Task assignment changed while the failed order status, order reference and outstanding bag count remained consistent. Assignment history, dispatched bag scans and the original failure reason remained visible. |
| G. Cash settlement | The Manager recorded a variance. Self-review returned 403. Super Admin independently approved it. Settlement detail retained the received amount, original receiver, review actor, and order references. |
| H. Security | Cross-store and forbidden route access, self-approval, an excessive refund and a rejected mutation origin were verified. Authorized store switching, concurrent refresh and logout were exercised. |

## Verification

| Check | Result |
| --- | --- |
| Admin unit tests | 6 passed, 0 failed, 0 skipped |
| Production browser suite | 2 passed, 0 failed, 0 skipped. Both tests ran against the production build and together cover scenarios A through H. |
| Isolated browser API fixture | 1 passed, 0 failed, 0 skipped |
| Full backend regression | 197 passed, 0 failed, 0 skipped, with 182 dependency deprecation warnings. This run began before the final delivery-history and fiscal-read additions. The final browser run exercised those additions. |
| Final focused backend regression | 24 passed, 0 failed, 0 skipped, with 22 Alembic configuration warnings. Covers platform administration, fiscal and support operations, and fulfilment and delivery. |
| Customer Flutter | 23 passed, 0 failed, 0 skipped |
| Staff Flutter | 38 passed, 0 failed, 0 skipped |
| TypeScript and Next.js | Type checking and production build passed |
| Formatting and lint | Python checks and Admin formatting on changed application files passed. Admin lint passed with 8 existing starter warnings. The workspace-wide Admin formatting check reported drift in 164 unchanged files. |
| Contract and model | FastAPI snapshot, Admin projection and Alembic schema comparison passed |

## Remaining work and operating decisions

- Staff provisioning and credential maintenance use the existing operator CLI. The browser has directory, assignment, and enrollment visibility. Credential reset, account deactivation, and grant revocation still need guarded browser contracts and tests.
- The platform screen displays store status. Exceptional closure uses the guarded operations workflow. An independent store lifecycle change requires its own command.
- Payment exceptions and refunds are visible from order details and dashboard data. A dedicated provider reconciliation queue and detailed refund-attempt history remain open. Historical catalogue decisions and some other bounded workspace lists also need richer filters and independent history views.
- Some administrative forms accept nested JSON and UUID references from the contract. Further UX work includes record selectors, explicit state-dependent controls, and printable operational summary reports. Fiscal documents have printable views.
- Browser acceptance covers the scenarios listed above. Standalone coverage is still missing for several requested paths, including attachment preview, refund escalation, outbound notification replay, browser network interruption and recovered revision conflicts. Existing backend operations retain their domain checks.
- The Admin session store is in process with an eight-hour lifetime. A restart requires a fresh sign-in. A multi-instance deployment needs a shared session store and cross-instance refresh coordination. The first authorized store is the default until the operator selects another.
- Merchant, SMS, email, object storage, tax and fiscal review settings depend on the operating environment. The verification used test identities and providers. Live provider activation, production deployment and the pilot remain subject to separate approval.

The Phase 3 tracker records the implemented checkpoint and its remaining scope. [Phase 3 progress](phase-3-progress.md)

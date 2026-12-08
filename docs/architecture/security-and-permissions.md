# Security and permissions

The role grants come from the identity migration and the backend permission resolver. Active user and role assignments are evaluated on each protected operation. Store-scoped actions require a qualified assignment for the requested store. Where the permission is assignee-scoped, the service also verifies that the Rider owns the current assignment. App navigation is a convenience and cannot authorize a mutation.

| Role | MFA | Scope and grants |
| --- | --- | --- |
| Customer | Phone OTP | Own account, addresses, cart, quote, orders and support. May use hosted checkout on an owned pending order. |
| Receiver | Staff session | Assigned store. Receipt submission and review, ingestion editing, count observations and quarantine flags. Receipt submission also permits lookup of an eligible return by bag label and receipt into blocked custody. |
| Picker/Packer | Staff session | Assigned store and pick-task ownership. Claim or execute picks, pack and seal bags, report shortages, and physically scan authorized unpick work. |
| Rider | Staff session | Assigned store, current Rider task and own cash settlements. Accept assignment, scan bags, dispatch, collect approved delivery payment, report failure, and verify delivery OTP. |
| Call-desk Agent | Staff session | Assigned store and agent-bound assisted session. Exact phone lookup, limited consented address and cart access, quote read-back and assisted checkout. |
| Manager | Required | Assigned store. Review receipts, product and lot authenticity, quarantine, catalogue publication, pricing, fulfilment and delivery, inventory decisions, support, refunds within limits, and cash settlement. |
| Super Admin | Required | Global platform administration and applicable store review permissions. Manage stores, users, grants and policy, review escalations and replay failed notifications under explicit review. |

Manager and Super Admin permissions require a staff session with a verified second factor. The resolver does not infer other role grants from a privileged title. For example, the store Manager assigns a Rider or Picker and does not inherit the Rider's collection or the Picker's physical scan permission.

## Admin gateway and permission checks

The Admin app accepts MFA-verified Managers and Super Admins. The opaque cookie refers to an encrypted server-side Redis record and uses HttpOnly, SameSite=Strict and Secure for HTTPS. A write requires the configured browser origin and rejects cross-site fetch metadata. Every forwarded request uses the signed-in Staff token and an exact OpenAPI operation from the Admin allowlist. FastAPI validates the current grant, requested store, maker-checker rules, decision limits and resource associations. The Redis record has an eight-hour maximum TTL and an atomic refresh marker. An interrupted refresh invalidates the operation and discards the old credential. [Shared session ADR](../adr/0006-admin-shared-sessions.md)

| Operation group | Backend scope |
| --- | --- |
| Audit history | Global `platform.users.manage`. Filtered cursor reads return actor, store, action, outcome, resource and request correlation. Decision payloads and embedded secrets are excluded. |
| Directory, credentials and grants | Global `platform.users.manage` for directory, account state, credential enrollment and session revocation. Global `platform.roles.manage` for grants and revocation. Manager grants require an enrolled authenticator. Browser provisioning creates only store-scoped roles. Changes require verified MFA and an audited reason. The last effective Super Admin guard serializes privileged changes in PostgreSQL. |
| Platform setup and lifecycle | Global `platform.stores.manage` for legal entities, store configuration, coverage and lifecycle. Activation validates configuration. Deactivation rejects unsafe work while holding the commerce store lock. The actor, reason and command key remain in audit history. |
| Manager operational history | Authorized store plus each domain permission. Delivery history returns assignment, dispatch and verified-proof metadata without challenge data. Invoice and credit-note views require support decision authority and store linkage. |
| Notification operations | Scoped `fulfilment.monitor` for outbox reads and `platform.rules.manage` for replay. Attempt detail excludes payloads and provider credentials. |
| Reconciliation and reports | `refund.decide` scopes payment attempts, provider checks and refund processing to the selected store. Operational print views check the applicable inventory, fulfilment, delivery or financial permission and return private no-store responses. |

## Ownership, sensitive fields and separation of duties

| Surface | Enforcement |
| --- | --- |
| Customer resources | Owner checks apply to profiles, orders, payment reads, invoices, credit notes, address management, notification preferences, inbox and support. Profile writes accept the display name with the expected revision and an idempotency key. The inbox has an event allowlist and omits delivery payloads, provider responses, OTPs and internal messages. |
| Public discovery and cache | The selected store and publication eligibility scope catalogue search and category reads. The Customer app caches a bounded first page of public product cards by API origin, Customer scope and store. It labels data stale during network failure and verifies prices and availability online for commerce actions. |
| Assisted lookup and monitoring | Redis rate limits exact-phone POST lookups. Lookup is audited and returns an opaque session. Recovery requires the originating agent, assigned store, an active customer and an unexpired editable session. Consent gates private address and cart access. Monitoring returns operational state and omits phone numbers, payment links and customer credentials. |
| Staff and Rider access | Staff identity exposes workspace metadata for unrevoked authorized assignments. An active assigned Rider with delivery permission can read the delivery contact while their attempt remains open. Cash history filters both store and Rider. |
| Return handoff | `receipt.submit` permits a Receiver to resolve a known bag label and record physical handoff on a failed delivery in the assigned store. Manager-only delivery monitoring, approved reattempt, disposition and return closure retain their existing permission and MFA checks. |
| Offline label photos | Native app-private files are encrypted with per-origin, per-identity, per-store AES-GCM keys. A replay carries the original draft, store, revision, evidence and command keys. The transport binds queued drafts and attachment operations to the expected authenticated Staff identity. |
| Evidence and media | Original evidence objects are private and store-scoped. Public product media is re-encoded, separately approved and associated with the exact published version. |
| Catalogue approvals | A maker cannot independently approve their own protected product or lot work. New decisions retain the preceding history and scoped evidence. |
| Payments | Raw-body signature and merchant checks precede payment effects. Hosted URLs are private and expiring. Provider settlement is separate from client success. |
| Financial review | Manager authority caps apply to refunds. Offline payout and settlement variance require a separate reviewer. Invoices and credit notes are protected from modification after issuance. |
| OTP and sessions | OTP verifiers are keyed. Access and refresh tokens are stored as digests, refresh tokens rotate, and replay revokes the affected session. Nullable optional settings keep live notification delivery disabled until configured. |
| Operations | Store, order, SKU and custody locking protect physical and financial changes. Direct status edits by a client cannot bypass required payments, bag custody or approval. |

The default access lifetime is 15 minutes and the default refresh lifetime is 30 days. Account suspension, session expiration and explicit revocation are evaluated on access and refresh paths. The staff second factor uses a configured encryption key. Staff, customer-login and delivery authentication use distinct session or challenge contexts.

Audit records include actor, store, action, target and request reference. Ordinary logs should omit phone numbers, raw uploads, provider credentials, hosted payment URLs and OTP values. Evidence and payment endpoints apply private response controls. Transaction references and QR reports remain subject to the applicable provider and ingress configuration.

## Review boundaries

The API applies a 9 MiB byte ceiling to request bodies on mutation methods before parsing. Resource-specific limits still apply. Admin mutation bodies have smaller streaming limits, and Admin HTML uses a fresh per-response script nonce with framing disabled. See the [Phase 3.5 authorization coverage matrix](../security/authorization-coverage.md) and [security findings](../security/security-findings.md) for internal verification.

Phase 3.4 acceptance controls are mounted by opt-in test entry points on disposable loopback fixtures. Test startup verifies the isolated PostgreSQL and Redis settings. The normal FastAPI application returns 404 for the fixture controls even when acceptance flags are set. The Android inspection flag extends the disposable fixture lifetime and can seed a synthetic order through the normal checkout and capture services. [Integration runbook](../runbooks/system-integration.md)

The OpenAPI security schemes describe authentication. Store, owner, assignee, MFA and maker-checker rules are additionally enforced in the application. Some reporting and coordinated financial reads use cross-domain SQL joins within the monolith. These reads should remain scoped to the documented services. The physical dictionary identifies the relationships enforced by composite database keys. Additional application-level associations still require the stated service checks.

Live provider credentials, authenticated callback ingress, approved templates, retention schedules, and independent security review are release dependencies. Automated tests cover representative authorization, replay and isolation cases.

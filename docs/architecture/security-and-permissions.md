# Security and permissions

The role grants come from the identity migration and the backend permission resolver. Active user and role assignments are evaluated on each protected operation. Store-scoped actions require a qualified assignment for the requested store. Where the permission is assignee-scoped, the service also verifies that the Rider owns the current assignment. App navigation is a convenience and cannot authorize a mutation.

| Role | MFA | Scope and grants |
| --- | --- | --- |
| Customer | Phone OTP | Own account, addresses, cart, quote, orders and support. May use hosted checkout on an owned pending order. |
| Receiver | Staff session | Assigned store. Receipt submission and review, ingestion editing, count observations and quarantine flags. Independent review guards apply to inventory and evidence approvals. |
| Picker/Packer | Staff session | Assigned store and pick-task ownership. Claim or execute picks, pack and seal bags, report shortages, and physically scan authorized unpick work. |
| Rider | Staff session | Assigned store and current Rider task. Accept assignment, scan bags, dispatch, collect approved delivery payment, report failure, and verify delivery OTP. |
| Call-desk Agent | Staff session | Assigned store and agent-bound assisted session. Exact phone lookup, limited consented address and cart access, quote read-back and assisted checkout. |
| Manager | Required | Assigned store. Review receipts, product and lot authenticity, quarantine, catalogue publication, pricing, fulfilment and delivery, inventory decisions, support, refunds within limits, and cash settlement. |
| Super Admin | Required | Global platform administration and applicable store review permissions. Manage stores, users, grants and policy, review escalations and replay failed notifications under explicit review. |

Manager and Super Admin permissions require a staff session with a verified second factor. The resolver does not infer other role grants from a privileged title. For example, the store Manager assigns a Rider or Picker and does not inherit the Rider's collection or the Picker's physical scan permission.

## Ownership, sensitive fields and separation of duties

| Surface | Enforcement |
| --- | --- |
| Customer resources | Owner checks apply to orders, payment reads, invoices, address management and support. Foreign resource identifiers do not grant visibility. |
| Assisted lookup | Exact phone number goes in a POST body. Redis rate limits lookup. Access is audited, and the response contains an opaque session instead of a customer token. Consent is required before address access. |
| Staff and Rider access | Store and role checks precede commands. Rider work reveals only needed delivery details once assigned and accepted. |
| Evidence and media | Original evidence objects are private and store-scoped. Public product media is re-encoded, separately approved and associated with the exact published version. |
| Catalogue approvals | A maker cannot independently approve their own protected product or lot work. New decisions retain the preceding history and scoped evidence. |
| Payments | Raw-body signature and merchant checks precede payment effects. Hosted URLs are private and expiring. Provider settlement is separate from client success. |
| Financial review | Manager authority caps apply to refunds. Offline payout and settlement variance require a separate reviewer. Invoices and credit notes are protected from modification after issuance. |
| OTP and sessions | OTP verifiers are keyed. Access and refresh tokens are stored as digests, refresh tokens rotate, and replay revokes the affected session. Nullable optional settings keep live notification delivery disabled until configured. |
| Operations | Store, order, SKU and custody locking protect physical and financial changes. Direct status edits by a client cannot bypass required payments, bag custody or approval. |

The default access lifetime is 15 minutes and the default refresh lifetime is 30 days. Account suspension, session expiration and explicit revocation are evaluated on access and refresh paths. The staff second factor uses a configured encryption key. Staff, customer-login and delivery authentication use distinct session or challenge contexts.

Audit records include actor, store, action, target and request reference. Ordinary logs should omit phone numbers, raw uploads, provider credentials, hosted payment URLs and OTP values. Evidence and payment endpoints apply private response controls. Transaction references and QR reports remain subject to the applicable provider and ingress configuration.

## Review boundaries

The OpenAPI security schemes describe authentication. Store, owner, assignee, MFA and maker-checker rules are additionally enforced in the application. Some reporting and coordinated financial reads use cross-domain SQL joins within the monolith. These reads should remain scoped to the documented services. The physical dictionary identifies the relationships enforced by composite database keys. Additional application-level associations still require the stated service checks.

Live provider credentials, authenticated callback ingress, approved templates, retention schedules, and independent security review are release dependencies. Automated tests cover representative authorization, replay and isolation cases.

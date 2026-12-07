# White Cloud Supermarket — Identity and Platform ERD

**Design stage:** Phase 2.2 · Draft 0.1

**Baseline:** White_Cloud_Supermarket_Workflow_v2.pdf, sections 1–3, 19–20.

**Scope:** Identity, authentication, authorization, dark stores and serviceability. This is a logical ERD and preliminary data dictionary, not executable DDL. Delivery fee, capacity, GST, catalogue, inventory and order tables will be specified separately.

## 1. Logical architecture

- `app/modules/identity` owns user identities, customer and staff profiles, addresses, credentials, authentication sessions and RBAC.
- `app/modules/platform` owns legal entities, stores, store opening hours and service areas.
- `app/modules/audit` owns append-only audit events, including authentication, permissions, store changes and sensitive reads. Its full schema will be designed separately.
- All tables share PostgreSQL and a single SQLAlchemy declarative base. No independent databases per client.

## 2. Identity and access ERD

```mermaid
erDiagram
    USERS ||--o| CUSTOMER_PROFILES : has
    USERS ||--o| STAFF_PROFILES : has
    STAFF_PROFILES ||--o| STAFF_CREDENTIALS : authenticates_with
    STAFF_PROFILES ||--o{ MFA_CREDENTIALS : enrolls
    CUSTOMER_PROFILES ||--o{ CUSTOMER_ADDRESSES : saves
    USERS ||--o{ AUTH_SESSIONS : opens
    AUTH_SESSIONS ||--o{ REFRESH_TOKENS : rotates
    USERS o|--o{ OTP_CHALLENGES : may_identify
    USERS ||--o{ USER_ROLES : assigned
    ROLES ||--o{ USER_ROLES : grants
    STORES o|--o{ USER_ROLES : scopes
    ROLES ||--o{ ROLE_PERMISSIONS : includes
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : mapped_to
```

A user belongs to exactly one account type, CUSTOMER or STAFF; the optional profile relationships in the diagram are subject to this exclusive-or invariant. An unregistered customer's OTP challenge can exist before the user is created. A null store scope is permitted only for the customer and super-admin roles.

## 3. Store and service-area ERD

```mermaid
erDiagram
    LEGAL_ENTITIES ||--o{ STORES : operates
    STORES ||--o{ STORE_SCHEDULES : versions
    STORE_SCHEDULES ||--o{ STORE_OPERATING_HOURS : schedules
    STORES ||--o{ STORE_CLOSURES : suspends
    STORES ||--o{ STORE_SERVICE_AREAS : serves
    SERVICE_AREAS ||--o{ STORE_SERVICE_AREAS : assigned_to
    STORES o|--o{ USER_ROLES : scopes
    CUSTOMER_PROFILES ||--o{ CUSTOMER_ADDRESSES : saves
```

An address is an independently owned customer record, not permanently assigned to a store. Serviceability must be evaluated at checkout. Orders will snapshot their delivery address, selected store and service area.

## 4. Preliminary data dictionary

Notation: PK = primary key, FK = foreign key, UQ = unique. Unless noted, identifiers are UUID, timestamps are TIMESTAMPTZ, and mandatory fields are NOT NULL. Mutable configuration and profile records include created_at and updated_at; event records retain their original timestamps. FK deletion is restrictive for operational and audit history. The final physical schema will define all checks and indexes explicitly.

| Table | Key fields / relationships | Constraints and purpose |
|---|---|---|
| users | id PK; account_type; status; created_at; updated_at | CUSTOMER or STAFF; ACTIVE, SUSPENDED, DISABLED (proposed). Do not delete identities referenced by transactions. |
| customer_profiles | user_id PK/FK users, phone_e164 UQ, phone_verified_at, nullable display_name, revision | Created after verified phone OTP. An owned display-name update requires the expected profile revision. |
| staff_profiles | user_id PK/FK users; employee_code UQ; login_name UQ; display_name; contact_phone nullable | Staff identities are provisioned by authorized Super Admin, not customer signup. Login name normalized. |
| staff_credentials | staff_id PK/FK staff_profiles; password_hash; changed_at | Password hashes only, never plaintext. Credential updates revoke relevant sessions. Proposed Argon2id. |
| mfa_credentials | id PK; staff_id FK; method; encrypted_secret nullable; key_version nullable; verified_at nullable; revoked_at nullable | MFA required for Manager and Super Admin. TOTP is a proposed first method; encryption keys external to DB. Do not expose secrets in logs. |
| roles | id PK; code UQ; name | Seven system roles, fixed codes. Role scope and account-type compatibility enforced. |
| permissions | id PK; code UQ; description | Stable, granular action codes, not UI labels. |
| role_permissions | role_id FK; permission_id FK; composite PK | Explicit role-to-permission mapping; no duplicate grant. |
| user_roles | id PK; user_id FK; role_id FK; store_id nullable FK; granted_by nullable FK users; granted_at; revoked_at nullable; revoked_by nullable FK users | Store-specific staff roles; only CUSTOMER and SUPER_ADMIN are global. Partial unique indexes on active assignments, including separate treatment of null store scope. Bootstrap system grant is audited. |
| auth_sessions | id PK; user_id FK; client_type; created_at; last_seen_at nullable; expires_at; revoked_at nullable; mfa_verified_at nullable | Session-specific authentication context. Expired/revoked sessions cannot refresh. |
| refresh_tokens | id PK; session_id FK; token_hash UQ; parent_token_id nullable FK refresh_tokens; issued_at; expires_at; used_at nullable; revoked_at nullable | Each rotation consumes its predecessor atomically; detect reuse and revoke session/token family. Parent must belong to same session. |
| otp_challenges | id PK; user_id nullable FK; phone_e164; purpose; code_digest; key_version; created_at; expires_at; consumed_at nullable; failed_attempts; max_attempts | Server-generated OTP; keyed digest with external secret; expiry, attempt limits and one-time use. Do not store plain OTP. |
| customer_addresses | id PK; customer_id FK customer_profiles; label; recipient_name; contact_phone; building; street; locality; landmark; city; state; postal_code; country_code; optional paired coordinates; delivery instructions; is_default; archived_at; revision and timestamps | At most one active default per customer. Checkout will snapshot the address independently of later edits. |
| legal_entities | id PK; code UQ; legal_name; status; registered_address fields | Legal business identity. GST registrations and invoice numbering belong to later taxation/invoicing design; do not assume one GSTIN per entity. |
| stores | id PK; legal_entity_id FK; code UQ; name; status; timezone; address fields; latitude nullable; longitude nullable | One company-operated dark store; timezone defaults to Asia/Kolkata as pilot configuration. No walk-in checkout. |
| store_schedules, store_operating_hours | Store schedule header with effective dates, revision, actor and reason. Child weekday and minute bounds are non-overlapping. | Local dates and hours. A closed day has no intervals. Split overnight work at midnight. |
| store_closures | Store, UTC start and end, reason, actor and revision, with cancellation metadata. | Active closures override scheduled hours and suppress affected capacity windows. |
| service_areas | id PK; code UQ; name; status; coverage_rule_type; coverage_rule JSONB | Proposed abstract coverage rule; exact postal-code/polygon coverage strategy still to be confirmed. Rule validation is required before activation. |
| store_service_areas | id PK; store_id FK; service_area_id FK; priority; active; UQ(store_id, service_area_id) | Many-to-many coverage. If several eligible stores serve an address, use a deterministic policy; proposed priority then store code, subject to operational confirmation. |

## 5. RBAC scope and integrity rules

| Role code | Scope | Core responsibility |
|---|---|---|
| CUSTOMER | Global, own resources only | Browse, checkout, track, support |
| RECEIVER | Assigned store | Receive stock, ingestion drafts, cycle counts |
| PICKER_PACKER | Assigned store | Pick, pack, unpick |
| RIDER | Assigned store and assigned delivery task | Delivery, collection, OTP |
| CALL_DESK_AGENT | Assigned store | Exact-phone lookup, consent, assisted orders |
| MANAGER | Assigned store | Review, verify, publish, exceptions, support/refunds |
| SUPER_ADMIN | Global | Platform administration, escalations, audited assisted orders |

Proposed MVP guardrail: at most one active operational staff role per user per store; users can have store assignments in multiple stores, but global SUPER_ADMIN cannot coexist with operational assignments. This is a deliberate least-privilege design proposal, not a rule explicitly defined by the workflow. If cross-store role combinations are allowed later, permission evaluation and maker-checker rules must still prevent bypasses. Customer identities cannot receive staff roles; customer and employee accounts are separate even for the same person.

- Only Receiver may create/submit ordinary stock receipts. Manager and Super Admin cannot do so. Do not implement a blanket super-admin bypass.
- Permissions are checked on the server for each action and resource, including store and ownership/assignment scope.
- Creator/editor cannot approve the same product version; receiver cannot verify the same lot. Later product/inventory tables must preserve contributor and receiver identities.
- Manager and Super Admin require MFA; sensitive actions may require recent reauthentication. Role revocation and account suspension must be effective server-side, not wait for frontend logout.
- Exact-phone lookup is a narrowly authorized, rate-limited, audited action. Proposed API uses POST with body rather than a phone query parameter. Do not log raw phone values or OTPs.
- Global role grants, revocations, login events, sensitive customer lookups and store changes are auditable. Initial Super Admin provisioning is controlled and must not be public signup.
- Role and scope checks, exclusive profiles, active assignment uniqueness, and token rotation need database constraints where feasible plus transactional service checks; ordinary CHECK constraints cannot validate related table rows.

## 6. Authentication flow

Customer: normalize phone → issue rate-limited OTP challenge → verify keyed digest, expiry and attempt limit → consume challenge atomically → create/find customer identity and customer role → issue session/access token and refresh token.

Staff: provision account → verify individual credential → required MFA for privileged roles → issue session and access/refresh tokens. Staff authorization uses current account and role state and validates store/resource scope. Store selection never grants permissions.

Refresh: lock session and refresh token → check unused, unexpired, not revoked → consume old token and issue replacement in one transaction. Reuse detection revokes the session. Store token hashes, not raw tokens. Proposed access lifetime 15 minutes and refresh lifetime 30 days, configurable and subject to review.

## 7. Key implementation tests

- Customer signup creates exactly one customer identity and global customer role; concurrent verification cannot duplicate it.
- OTP expired, wrong, exhausted or already consumed is rejected; rate limits survive retries.
- Customer cannot access another customer's address or orders; rider cannot act on unassigned tasks.
- Staff cannot access a store without assignment; manager cannot receive ordinary stock; Super Admin cannot bypass receipt or self-approval restrictions.
- Manager/Super Admin cannot establish privileged session without required MFA.
- Concurrent refresh has one valid successor; reuse and account suspension revoke access as designed.
- Only one active default address per customer; overlapping store mappings resolve deterministically or fail closed until configured.

## 8. Open decisions and next work

- Confirm service-area coverage representation and overlap/routing policy against actual store delivery operations.
- Confirm staff multi-role policy, MFA enrolment/recovery, account recovery, phone number change and retention policies.
- Finalize legal entity/registration and tax design with adviser; no current legal compliance claim.
- Define audit, rate limit and idempotency records alongside remaining logical domains. Add final database constraints, indexes and migrations only after dependency design.
- Alembic must import all implemented model modules before autogeneration. The existing empty Base.metadata and empty migration history are expected for now.

Next ERD: Catalogue, Product Ingestion and Authenticity (variants as sellable SKU, label versions, evidence, independent approvals, per-store listing). No migrations are created by this document.

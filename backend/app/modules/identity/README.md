# identity

Identity owns accounts, role assignments, and role-based permission checks. Migration `0002_identity_rbac` seeds the seven MVP roles and their explicit permissions. It creates no accounts or credentials.

Resource-owning services call `has_permission` with a trusted actor and the store, owner, or assignee from the resource they loaded. Managers and Super Admins require server-verified MFA context. Resource-specific checks such as maker-checker restrictions and refund limits remain in the owning services.

Trusted provisioning code can call `grant_role` and `revoke_role` inside its transaction. The grant request UUID supports safe retries, and revocation targets a specific assignment. Staff can hold multiple distinct operational roles in the same store or across multiple stores. Duplicate active grants for the same user, store and role are prohibited. Permissions are the union of active grants in the requested scope, subject to MFA and resource-level restrictions; selecting a workspace changes the client interface, not the authenticated identity. Independent approvals always compare user IDs, not workspace roles. The global Super Admin role is exclusive with operational assignments.

## Staff sign-in

Apply Alembic head before using the staff endpoints. For privileged staff, configure a Fernet key in `STAFF_MFA_ENCRYPTION_KEY` for the API container. Protect the same key across restarts. Changing the sole key requires a migration of existing enrollment secrets or controlled re-enrollment.

From the repository root, a trusted operator can run the interactive provisioning command:

```powershell
docker compose exec api python -m app.modules.identity.provision_staff --login pilot.admin --employee-code EMP-001 --display-name "Pilot Admin" --role SUPER_ADMIN
```

The command prompts for the password. Use `--store-id` for an operational role. For Manager and Super Admin, pass the displayed enrollment URI to the staff member through the trusted enrollment channel. The first successful authenticator code confirms enrollment.

| Endpoint | Contract |
|---|---|
| `POST /v1/staff/auth/login` | Accepts `login_name`, `password`, and `totp_code` for privileged roles. Returns bearer access and refresh tokens and their expiry timestamps. Invalid credentials return `401`. Account and source limits apply during a five-minute window. |
| `POST /v1/staff/auth/refresh` | Accepts `refresh_token` and replaces both tokens. A used token revokes the session when replayed. Clients should make a single refresh request at a time and sign in again after an indeterminate refresh result. |
| `GET /v1/staff/auth/me` | Accepts the current bearer token. Returns staff identity, MFA status and role/store assignments available to that session. |
| `POST /v1/staff/auth/logout` | Accepts the current bearer token and revokes the session. Repeated logout has the same effect. |

The API stores password hashes, encrypted authenticator seeds and token digests. Resource services can use `get_staff_actor` to resolve the authenticated actor before checking permissions. Credential recovery and the staff client integration are separate slices.

## Customer OTP

`POST /v1/customer/auth/otp` accepts an E.164 phone number. The response contains a challenge ID and expiry. `POST /v1/customer/auth/otp/confirm` consumes a valid six-digit code once and returns a customer session. Customer `refresh`, `logout` and `me` routes use sessions scoped to the customer account type.

The OTP service stores keyed digests, supersedes earlier pending codes, and limits each challenge to five wrong attempts within five minutes. Challenge creation is rate-limited by source and phone number. The repository uses a test sender for integration tests. Live requests return `503` until an SMS adapter is configured in `get_otp_sender` and `CUSTOMER_OTP_SECRET` is set to a separate random secret of at least 32 bytes. The provider adapter must use the supplied message UUID as its delivery idempotency reference.

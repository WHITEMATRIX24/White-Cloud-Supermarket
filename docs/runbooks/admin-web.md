# Admin Web local and deployment configuration

## Local development

Start the normal development services with the opt-in Admin Redis overlay.

```powershell
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d
```

From `apps/admin-web`, install with `bun install --frozen-lockfile`. Copy `env.example.txt` to `.env.local`. Set `ADMIN_API_ORIGIN`, `ADMIN_APP_ORIGIN` and `ADMIN_SESSION_REDIS_URL`. The browser URL must match `ADMIN_APP_ORIGIN` including its protocol and port. Generate a 32-byte random key and save its 64-character hexadecimal encoding as `ADMIN_SESSION_KEY` in the ignored local environment. Run `bun run dev`.

Use the trusted Staff operator procedure for the first Super Admin and verify its MFA. A Super Admin with verified MFA can then provision a store role in Staff access. Hand the one-time code to the intended staff member through an approved private channel. The staff member visits `/enrollment`, sets their own password and enrolls their authenticator when presented. Enrollment codes expire after 15 minutes and are consumed when a password is set. If a code or authenticator setup is lost before completing enrollment, use the reviewed credential reset workflow.

## Production-runtime configuration

Set the exact public HTTPS origin in `ADMIN_APP_ORIGIN` and the private FastAPI origin in `ADMIN_API_ORIGIN`. From every Admin instance, use the same Redis primary and `ADMIN_SESSION_KEY`. Supply the key and Redis access credential through a deployment secret store. HTTPS requires an authenticated `rediss://` connection. The Admin Redis principal should have access only to `white-cloud:admin:session:*` and the commands used by the application, including the atomic Lua operation. Restrict access at the network layer and use a dedicated session capacity and eviction policy. Redis records hold encrypted tokens with a bounded TTL of eight hours.

When rotating the Admin key, plan for existing sessions to end and coordinate rollout to every instance. Treat Redis availability as necessary for Admin login and recovery. A failed or ambiguous upstream token rotation invalidates that browser session. Operators reauthenticate with Staff MFA. FastAPI stays authoritative for grants, revocation and commerce actions.

Before activating newly configured stores, use the readiness check in Platform. Deactivation is rejected while operational work remains. Resolve pick, delivery, return, settlement and refund exceptions through their existing workspaces. Temporary interruptions use the exceptional-closure workflow. Use the dedicated payment queue and existing provider configuration for reconciliation. The project uses local or test provider adapters for acceptance. [Local development](local-development.md) · [Transactional messaging](transactional-messaging.md) · [Fiscal review](fiscal-review.md)

## Two-instance browser verification

Run `bun run build` from `apps/admin-web`. Start a disposable fixture from the repository root.

```powershell
docker compose -p white-cloud-admin-final-wire -f docker-compose.test.yml -f docker-compose.admin-test.yml run --rm --publish 127.0.0.1:18043:8000 -e WHITE_CLOUD_ADMIN_E2E=true test python -m pytest -qs tests/admin_web_live_fixture.py
```

Start two separate production Admin processes with `bun run start --hostname 127.0.0.1 --port 3033` and the corresponding command for 3034. Set each process's `ADMIN_APP_ORIGIN` to its own loopback URL. Both use `http://127.0.0.1:18043` as the API origin, `redis://127.0.0.1:16391/3` as the session store, and the same randomly generated test encryption key. Start an isolated Chromium profile with the local CDP port 9333. Set `WHITE_CLOUD_ADMIN_E2E=true` and run `bun test ./scripts/admin-browser-check.ts` from `apps/admin-web`. Start a new fixture for each run because real MFA codes are replay-protected.

The browser uses test-only identities and deterministic payment, evidence and messaging adapters. The fixture uses separate PostgreSQL and Redis containers. [Acceptance evidence](../clients/admin-web-implementation-report.md)

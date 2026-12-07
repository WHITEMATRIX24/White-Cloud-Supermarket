# White Cloud Supermarket Admin

The Admin application uses the existing Next.js App Router, shadcn/ui, Tailwind CSS, TanStack Query and TanStack Table stack. Managers sign in with their Staff credentials and MFA and select an assigned store. Super Admins gain platform workspaces through their global grants.

## Local development

1. Start the project's FastAPI backend in the usual local environment.
2. From this directory, install dependencies with `bun install --frozen-lockfile`.
3. Copy `env.example.txt` to `.env` and set `ADMIN_API_ORIGIN` to the backend. Set `ADMIN_APP_ORIGIN` to the exact origin used in the browser, including its port. Use the same host in your browser. Local HTTP is supported on loopback.
4. Run `bun run dev` and sign in with an authorized, MFA-enrolled Staff account.

The Admin server holds Staff tokens in its process memory. A restart ends browser sessions and requires users to sign in again. A replicated deployment needs a common session store with coordinated refresh.

## Verification

Run `bun run contract:check`, `bun test src/features/operations`, `bun run typecheck`, `bun run lint` and `bun run build`. After an approved OpenAPI update, use `bun run contract:sync` to refresh the checked-in projection.

The opt-in browser test expects a production build at `http://127.0.0.1:3033`, a disposable test backend at `http://127.0.0.1:18043`, and a local Chromium CDP listener on port 9333. Use a separate temporary browser profile. Start the app with `bun run start --hostname 127.0.0.1 --port 3033` and set both origin variables to match. From the repository root, run the following to start the local test API.

```sh
docker compose -p white-cloud-admin-wire -f docker-compose.test.yml run --rm --publish 127.0.0.1:18043:8000 -e WHITE_CLOUD_ADMIN_E2E=true test python -m pytest -qs tests/admin_web_live_fixture.py
```

From this directory, set `WHITE_CLOUD_ADMIN_E2E=true` in the environment and run `bun test ./scripts/admin-browser-check.ts`. Start a new fixture for each run so the Staff identities and MFA challenges are fresh. The fixture uses local providers, PostgreSQL, and Redis. [Implementation report](../../docs/clients/admin-web-implementation-report.md)

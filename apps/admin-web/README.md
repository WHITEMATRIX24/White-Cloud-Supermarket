# White Cloud Supermarket Admin

The Admin app uses the existing Next.js App Router, shadcn/ui, Tailwind CSS, TanStack Query and TanStack Table stack. Managers sign in with their Staff credentials and MFA, then select an assigned store. Super Admins also see the platform workspaces.

For local setup, shared Redis configuration and the two-instance production browser suite, see the [Admin runbook](../../docs/runbooks/admin-web.md). Privileged browser sessions are opaque and shared through Redis.

Run `bun run contract:check`, `bun test src/features/operations`, `bun run typecheck`, `bun run lint` and `bun run build`. After an approved OpenAPI update, use `bun run contract:sync` to refresh the checked-in projection. [Implementation report](../../docs/clients/admin-web-implementation-report.md)

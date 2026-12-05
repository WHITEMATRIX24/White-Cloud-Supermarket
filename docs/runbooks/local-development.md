# Local development runbook

## Prerequisites

- Git
- Docker Desktop with Compose v2
- Python 3.12 for local backend development (container uses Python 3.12)
- Node.js version supported by the imported Next.js starter
- Flutter/Dart versions required by the imported Flutter starter

## First setup

1. Run the starter import script from the repo root.
2. Copy `.env.example` to `.env`.
3. Run `docker compose up --build`.
4. Confirm `/health/live` returns `{"status":"ok"}`.
5. Confirm `/health/ready` reports database readiness.
6. Add the first Alembic migration only after the initial domain schema is agreed.

## Important local-only credentials

The Docker Compose credentials are for local development only. Never expose these ports publicly or reuse these credentials in staging/production.

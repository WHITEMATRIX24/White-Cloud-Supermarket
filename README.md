# White Cloud Monorepo

Custom cloud-supermarket platform with three clients and one FastAPI modular-monolith backend.

## Product clients

- `apps/customer-app`: Flutter customer application.
- `apps/staff-app`: Flutter staff application (Receiver, Picker/Packer, Rider, Call-desk Agent modes).
- `apps/admin-web`: Next.js + TypeScript admin application (Manager and Super Admin).

## Platform

- `backend`: Python 3.12, FastAPI, Pydantic v2, SQLAlchemy 2, Alembic.
- PostgreSQL 16: transactional source of truth.
- Redis + Celery: cache and asynchronous work; never the stock authority.
- S3-compatible object storage: private product media, label photos and evidence.
- OpenAPI: API contract source for generated client SDKs.

## Quick start

The repository includes the customer app, staff app, Admin Web and backend. Work from the existing source. Reimporting starter templates would overwrite the applications.

### 1. Configure the local environment

Start Docker Desktop and open a terminal in the repository root. Keep your existing `.env` if present. For a fresh checkout, copy the example and configure local credentials.

Windows PowerShell

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
```

macOS or Linux

```bash
test -e .env || cp .env.example .env
```

Keep credentials and private configuration out of Git.

### 2. Start backend services

```bash
docker compose up -d --build
docker compose exec api alembic upgrade head
docker compose ps
```

Use the migration command only against your local development database.

### 3. Check local services

- [API documentation](http://localhost:8000/docs)
- [Liveness](http://localhost:8000/health/live)
- [Readiness](http://localhost:8000/health/ready)
- [Mailpit](http://localhost:8025)

### 4. Check the service configuration and Admin Web contract

The [versioned OpenAPI snapshot](contracts/openapi/v1.json) is used by Admin Web and backend validation. Run these checks from the repository root with Bun and the admin dependencies installed.

```bash
docker compose config --services
cd apps/admin-web
bun run contract:check
```

### 5. Run the backend tests

From the repository root, use the dedicated test configuration. It starts disposable PostgreSQL and Redis services and builds a separate test image. Keep the `-f docker-compose.test.yml` option on every command to isolate test data from development data.

```bash
docker compose -f docker-compose.test.yml build test
docker compose -f docker-compose.test.yml run --rm test
docker compose -f docker-compose.test.yml down --volumes
```

## Architecture rules

1. All three clients use the same backend APIs and domain rules.
2. PostgreSQL is authoritative for orders, payments, reservations and inventory.
3. Redis is not a stock counter or order authority.
4. All important write operations must be idempotent.
5. Inventory ledger events are append-only.
6. Modules communicate through service interfaces; do not reach into another module's repositories or tables.
7. Enforce store scope and roles in the backend, never only in the UI.
8. Offline staff records are pending until server validation; they never directly change sellable stock.
9. Order, payment and reservation states remain separate state machines.
10. Do not add the deferred Reviews & Feedback module to the MVP.

## Phase 2 development

Run `docker compose exec api alembic current` to check the local database revision. See the [implementation tracker](docs/architecture/phase-2-completion-tracker.md), [architecture](docs/architecture/OVERVIEW.md), [client contracts](docs/clients/api-integration-guide.md) and [local development runbook](docs/runbooks/local-development.md).

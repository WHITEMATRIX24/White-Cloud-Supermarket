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

## Repository status

This package is the initial monorepo scaffold. The backend skeleton and local infrastructure files are included. The selected upstream starters are imported by `scripts/bootstrap-starters.ps1` (Windows) or `scripts/bootstrap-starters.sh` (macOS/Linux). Those scripts require Git and internet access. The upstream repositories are not vendored in this archive because the build environment could not resolve GitHub during assembly.

The import script preserves each upstream repository's licence and notice files. After importing, review `docs/STARTER_IMPORT_STATUS.md` and each app's README before running it. Authentication in the admin and Flutter starter projects is demonstration/provider-specific scaffolding and must be replaced with White Cloud's FastAPI-backed authentication before production.

## Quick start

### 1. Import the selected starters

Windows PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\bootstrap-starters.ps1
```

macOS/Linux:

```bash
chmod +x scripts/bootstrap-starters.sh
./scripts/bootstrap-starters.sh
```

### 2. Configure environment

```bash
cp .env.example .env
```

On Windows PowerShell:

```powershell
Copy-Item .env.example .env
```

Change development secrets before exposing any service beyond localhost.

### 3. Start backend services

```bash
docker compose up --build
```

API: <http://localhost:8000>
OpenAPI: <http://localhost:8000/docs>
Liveness: <http://localhost:8000/health/live>
Readiness: <http://localhost:8000/health/ready>

### 4. Run backend checks

From the repository root, run the PostgreSQL and Redis integration suite against the dedicated test services:

```bash
docker compose -f docker-compose.test.yml run --rm test
```

For local Python checks:

```bash
cd backend
python -m venv .venv
```

Activate the environment, then install:

```bash
pip install -e ".[dev]"
pytest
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

The local backend uses migration `0022_business_operations`. See the [implementation tracker](docs/architecture/phase-2-completion-tracker.md), [architecture](docs/architecture/OVERVIEW.md), [client contracts](docs/clients/api-integration-guide.md) and [local development runbook](docs/runbooks/local-development.md).

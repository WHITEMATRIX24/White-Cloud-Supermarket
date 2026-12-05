# Local development runbook

## Prerequisites

- Git
- Docker Desktop with Compose v2
- Python 3.12 for local backend development (container uses Python 3.12)
- Node.js version supported by the imported Next.js starter
- Flutter/Dart versions required by the imported Flutter starter

## First setup

1. Open the repository root. The committed client starters are ready to install.
2. Copy `.env.example` to `.env`.
3. Run `docker compose up --build`.
4. Confirm `/health/live` returns `{"status":"ok"}`.
5. Confirm `/health/ready` reports database readiness.
6. Apply the existing Alembic history with `docker compose exec -T api alembic upgrade head`. Confirm the current revision with `docker compose exec -T api alembic current` and use the [migration map](../database/migration-dependency-map.md) for dependencies.

## Inventory worker and isolated tests

Apply pending migrations to the development database before starting the worker and scheduler. Compose starts one `beat` service. Run a single scheduler per environment and scale workers independently. Defaults are 15 minutes for expiry and current shelf-life policy review and 24 hours for reconciliation.

```powershell
docker compose exec -T api python -m alembic upgrade head
docker compose up -d worker beat
docker compose -f docker-compose.test.yml run --rm test
```

The test project uses the local `white-cloud-api` image, a disposable PostgreSQL database and a separate Redis instance with no published ports. Build the API image with `docker compose build api` when dependencies change.

Revision `0011_delivery_foundation` installs the PostgreSQL `btree_gist` extension in `public` if needed. In environments where the migration role cannot install extensions, provision it before running Alembic. Configure real schedules, capacity policies and reviewed delivery tax and fee profiles before expecting a delivery estimate for a covered postcode.

## Commerce integration

Apply migrations through `0022_business_operations` before restarting API, worker and Beat. Keep one Beat scheduler. Checkout starts disabled. Set `COMMERCE_CHECKOUT_ENABLED=true` for an explicitly enabled local or test exercise. Staff and customer identities, addresses, approved and priced stock, delivery configuration, and reviewed tax profiles are required to exercise the complete flow.

To exercise signed payment processing, use `CHECKOUT_PAYMENT_PROVIDER=local` and an ignored local `CHECKOUT_PAYMENT_WEBHOOK_SECRET` of at least 32 characters. The local adapter supplies a deterministic hosted URL and simulates provider observations. Call-desk ordering also requires `ASSISTED_CHECKOUT_ENABLED=true`. Set `ASSISTED_PAY_AT_DOOR_STORE_IDS` to the JSON list of approved test store IDs to exercise collection due.

The delivery integration suite uses separate Picker/Packer, Rider, and Manager actors. Delivery OTP verification uses an ignored local `DELIVERY_OTP_SECRET` and an injected test sender. The default delivery policy permits two attempts per delivery task.

The transactional outbox is available with SMS disabled. Use the approved local SMS provider and test templates for deterministic verification. For a real provider, follow the [transactional messaging onboarding guide](transactional-messaging.md).

The isolated suite covers checkout races, quote revalidation, rollbacks, hold expiry, quarantine and closure handling. Run the commerce subset in the dedicated services with the command below. The suite configures the checkout gate inside its test process.

```powershell
docker compose -f docker-compose.test.yml run --rm test python -m pytest -q tests/test_commerce_foundation.py
```

`commerce.sweep` runs every 60 seconds by default. It releases expired holds and processes pending quarantine and closure cases. Use the scoped Manager exception views to investigate cases requiring manual reconciliation. Keep the checkout gate disabled outside local/test environments.

## Important local-only credentials

The Docker Compose credentials are for local development only. Never expose these ports publicly or reuse these credentials in staging/production.

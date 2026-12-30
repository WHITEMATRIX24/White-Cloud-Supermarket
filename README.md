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

## Local setup for a new teammate

Start with [the tools](#1-install-the-tools), then [clone the repository](#2-clone-the-repository), [configure local credentials](#3-create-local-configuration), [start the backend](#4-start-the-backend), and [sign in to Admin Web](#5-create-the-first-super-admin-and-run-admin-web). For shopping and fulfilment, continue with [store setup](#6-set-up-a-local-store-and-staff), [the mobile apps](#7-run-the-flutter-apps) and [a test order](#8-test-an-order-locally). Returning developers can skip to [daily startup](#9-restart-update-and-test).

**What you get from GitHub** — All three clients, backend code, database migrations, tests and shared branding. Each developer runs their own local services. A fresh database has roles and permissions but **no stores, staff accounts, customer accounts, inventory, orders or product photos**. The company catalogue and previous developer's Docker volumes do not travel with a clone. Ask the project owner for an approved, sanitized database and matching object-storage export if you need identical test data. Keep such exports outside Git.

### 1. Install the tools

The examples use Windows PowerShell. Start with a short local path such as `C:\src`. Use separate terminals for Admin Web and each running Flutter app. Commands start at the repository root unless a block changes directory.

| Tool | What to install or check |
| --- | --- |
| Git | Git for your OS and a GitHub account with repository access |
| Docker | Docker Desktop with Linux containers and Compose v2. On Windows enable virtualization and the WSL 2 backend. Start Docker Desktop and wait for the engine. |
| Admin and configuration | Node.js 24 and Bun 1.4.5, matching the [CI workflow](.github/workflows/phase-2.yml) |
| Mobile development | Flutter 3.47.4 as used in CI, its bundled Dart SDK, Android Studio, Android SDK command-line tools, platform tools, Android emulator and JDK 17 |
| Sign-in | An authenticator app supporting time-based one-time passwords (TOTP) |

Docker supplies Python 3.12, PostgreSQL 16, Redis 7, the API, Celery, S3-compatible storage and Mailpit. You can skip the mobile tools when working only on Admin Web or the backend. Allow internet access for the first build, including the image processing model downloaded by [the backend Dockerfile](backend/Dockerfile).

```powershell
git --version
docker version
docker compose version
node --version
bun --version
```

For Android, install an emulator system image in Android Studio's Device Manager, create a virtual device and start it. Check the SDK, Java and licenses before building.

```powershell
flutter --version
flutter doctor --android-licenses
flutter doctor -v
flutter devices
adb devices
```

### 2. Clone the repository

```powershell
git clone https://github.com/WHITEMATRIX24/White-Cloud-Supermarket.git
cd White-Cloud-Supermarket
git status -sb
```

If GitHub reports that the repository cannot be found, check that you accepted the repository invitation and signed in with the correct GitHub account. Keep the full monorepo together. Both Flutter apps depend on [packages/brand](packages/brand).

### 3. Create local configuration

Run this block **from the repository root**. It creates `.env` from [.env.example](.env.example) and `apps/admin-web/.env.local` from [the Admin template](apps/admin-web/env.example.txt). It generates independent secrets on your computer, leaves existing files untouched, and writes no secret values to the terminal. On macOS or Linux, use `node - <<'JS'` in place of the first line and `JS` in place of the last line.

```powershell
@'
const fs = require("node:fs")
const random = require("node:crypto").randomBytes
const key = () => random(32).toString("hex")
function create(source, dest, values) {
  if (fs.existsSync(dest)) {
    console.log("Kept existing " + dest)
    return
  }
  const lines = fs.readFileSync(source, "utf8").split(/\r?\n/)
  const out = lines.map(line => {
    const name = line.split("=")[0].replace(/^#\s*/, "")
    if (!Object.hasOwn(values, name)) return line
    const value = values[name]
    delete values[name]
    return name + "=" + value
  })
  if (Object.keys(values).length) throw Error("Check template " + source)
  fs.writeFileSync(dest, out.join("\n"), {flag:"wx", mode:384})
  console.log("Created " + dest)
}
create(".env.example", ".env", {
  SECRET_KEY: key(),
  STAFF_MFA_ENCRYPTION_KEY: random(32).toString("base64url") + "=",
  CUSTOMER_OTP_SECRET: key(),
  DELIVERY_OTP_SECRET: key(),
  CHECKOUT_PAYMENT_WEBHOOK_SECRET: key(),
  S3_ACCESS_KEY: "whitecloud",
  S3_SECRET_KEY: key(),
  NOTIFICATION_SMS_PROVIDER: "local",
  LOCAL_MAILPIT_HOST: "mailpit",
  LOCAL_MAILPIT_PORT: "1025",
  MSG91_LOGIN_OTP_TEMPLATE: "local-login",
  MSG91_DELIVERY_OTP_TEMPLATE: "local-delivery",
  MSG91_PAYMENT_LINK_TEMPLATE: "local-payment"
})
create("apps/admin-web/env.example.txt", "apps/admin-web/.env.local", {
  ADMIN_SESSION_KEY: key()
})
'@ | node -
```

The block enables local OTP delivery through Mailpit. Checkout, assisted ordering and push notifications start disabled. For an existing setup, compare the following settings before continuing. Preserve the current keys, especially the one used to encrypt staff MFA credentials.

| File | Settings to verify |
| --- | --- |
| `.env` | `APP_ENV=local`, database host `db`, Redis host `redis`, `S3_ENDPOINT_URL=http://minio:9000`, `S3_ACCESS_KEY=whitecloud` and a generated `S3_SECRET_KEY` |
| `.env` | `STAFF_MFA_ENCRYPTION_KEY` is a Fernet key. Use separate random secrets of at least 32 characters for `SECRET_KEY`, `CUSTOMER_OTP_SECRET` and `DELIVERY_OTP_SECRET`. |
| `.env` | `NOTIFICATION_SMS_PROVIDER=local`, `LOCAL_MAILPIT_HOST=mailpit`, `LOCAL_MAILPIT_PORT=1025`, and the three local template names in the block above |
| `apps/admin-web/.env.local` | `ADMIN_API_ORIGIN=http://127.0.0.1:8000`, `ADMIN_APP_ORIGIN=http://localhost:3000`, `ADMIN_SESSION_REDIS_URL=redis://127.0.0.1:6379/3` and a 64-character hexadecimal `ADMIN_SESSION_KEY` |

Verify both paths are ignored. Keep passwords, MFA setup URIs, Firebase credentials and private environment files off GitHub.

```powershell
git check-ignore .env apps/admin-web/.env.local
```

### 4. Start the backend

Use the Admin development overlay on **every development Compose startup** so the host's Next.js server can reach Redis. The following commands start dependencies first, apply migrations, then start background jobs. Stop if a command fails. Only run migrations against your own development database.

```powershell
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml config --services
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --wait db redis minio mailpit
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --build api
docker compose exec -T api alembic upgrade head
docker compose exec -T api alembic current
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --build worker beat
docker compose ps
```

Expect seven services and a migration marked `(head)`. Run only one `beat` scheduler. The API checks for the local media bucket at startup and creates it if missing.

| Check | Expected result |
| --- | --- |
| [API liveness](http://127.0.0.1:8000/health/live) | `{"status":"ok"}` |
| [Database readiness](http://127.0.0.1:8000/health/ready) | `{"status":"ready","database":"ok"}` |
| [API explorer](http://127.0.0.1:8000/docs) | Interactive API documentation |
| [Mailpit](http://127.0.0.1:8025) | Local inbox for simulated SMS messages. SMTP uses port 1025. |
| [Object storage console](http://127.0.0.1:9001) | Use the local S3 access and secret keys. Port 9000 serves the storage API. |
| `docker compose port redis 6379` | `127.0.0.1:6379` with the overlay |

The API publishes port 8000 on the host network. Use a trusted development network and keep these local services private.

### 5. Create the first Super Admin and run Admin Web

Once per fresh database, run the following command in an **interactive terminal**. Leave the terminal attached so the password prompts work.

```powershell
docker compose exec api python -m app.modules.identity.provision_staff --login local.admin --employee-code LOCAL001 --display-name "Local Admin" --role SUPER_ADMIN
```

1. Choose a unique local password of 15–256 characters. Enter it twice.
2. Add the printed `otpauth://` URI to your authenticator. For manual entry, use the value of the `secret` parameter and choose time-based codes. Keep this private.
3. Start Admin Web in a separate terminal from the repository root.

```powershell
cd apps/admin-web
bun install --frozen-lockfile
bun run contract:check
bun run dev --hostname localhost --port 3000
```

Open [Admin Web](http://localhost:3000/login) using the exact configured origin. Sign in as `local.admin` with your password and current six-digit authenticator code. If you already have an account, use it instead of repeating the provisioning command. See [Admin Web operations](docs/runbooks/admin-web.md) for enrollment and recovery.

### 6. Set up a local store and staff

Use synthetic data on this computer. Skip any records that already exist in a restored development snapshot. The historical `backend/scripts/local_demo_*` files assume specific data and IDs. They are not a fresh-install seed.

1. In **Platform → Legal entities**, create a test entity such as `LOCAL_ENTITY`. In **Stores**, create `LOCAL_STORE`, select that entity and enter an IANA timezone such as `Asia/Kolkata`. Save its UUID. The new store starts inactive.
2. Create a **Service area**, then use **Postcode coverage** to link the store, service area and a test postcode such as `560001`.
3. In **Tax configuration**, set up a valid delivery tax profile. In **Delivery planning**, configure an operating schedule covering today, delivery fee rules for every covered area and a capacity policy. Use test-only values with current effective dates. Check the store lifecycle readiness list in Platform, resolve any missing items and activate the store. Generate capacity windows for the days you want to test.
4. In **Staff access**, create separate local users and assign them to the active store. Open [enrollment](http://localhost:3000/enrollment) in a private browser window for each new user. Set a password with their one-time enrollment code within 15 minutes and enroll MFA when prompted.
5. For a sellable test product, configure a category and its publication policy, supplier, stock bin and reviewed product tax settings. Receive a product and an unexpired lot as Receiver. Have a different authorized user verify product details, authenticity and stock. As Manager, set a valid price and end date, enable the listing and publish approved images.

| Role | Where to test |
| --- | --- |
| Super Admin | Admin Web platform configuration and staff access |
| Manager | Admin Web catalogue, verification, inventory, orders and support |
| Receiver | Staff app receiving and stock capture |
| Picker/Packer | Staff app picking and packing |
| Rider | Staff app delivery and proof of delivery |
| Call Desk Agent | Staff app assisted ordering after enabling step 8 |

Check the configured postcode at [the serviceability endpoint](http://127.0.0.1:8000/v1/serviceability?postal_code=560001). A healthy database alone does not guarantee delivery coverage or available stock.

### 7. Run the Flutter apps

Use two terminals, each starting at the repository root. Replace `emulator-5554` with the Android device ID from `flutter devices`. Both [customer](apps/customer-app/config/dev.example.json) and [staff](apps/staff-app/config/dev.example.json) development configs use `http://10.0.2.2:8000`, the Android emulator's route to your computer.

**Customer app**

```powershell
cd apps/customer-app
flutter pub get --enforce-lockfile
flutter run -d emulator-5554 --dart-define-from-file=config/dev.example.json
```

Choose a language, enter a test phone number and request a code. Find the latest matching `local-login` message in [Mailpit](http://127.0.0.1:8025) and use its `VAR1` value. Local mode sends no real SMS. Complete the profile and add an address in a covered postcode to test shopping.

**Staff app**

```powershell
cd apps/staff-app
flutter pub get --enforce-lockfile
flutter run -d emulator-5554 --dart-define-from-file=config/dev.example.json
```

Use the staff login created in step 6 and select the assigned store and workspace. A customer OTP cannot sign in a staff member.

**Physical Android phone over USB**

Enable USB debugging on your test phone, approve the computer, then run the following from either Flutter app directory after fetching dependencies. Replace the example ID with the serial shown by `adb devices`. Repeat the reverse command after reconnecting the phone.

```powershell
adb devices
adb -s DEVICE_ID reverse tcp:8000 tcp:8000
flutter run -d DEVICE_ID --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

To build a debug APK for that USB setup, run the following from each app directory. The APK uses the same USB port mapping and needs the backend running. Each build writes to its own `build/app/outputs/flutter-apk/app-debug.apk`.

```powershell
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8000
adb -s DEVICE_ID install -r build/app/outputs/flutter-apk/app-debug.apk
```

For Wi-Fi testing, use the development computer's current private IPv4 address on the same trusted network. Match the host in the app's `android/app/src/debug/res/xml/local_network.xml` and the build's `API_BASE_URL`, then rebuild. Keep machine-specific IP edits local. Use USB if you want to avoid changing these files.

### 8. Test an order locally

This step is optional for UI development. Complete the store, inventory, pricing, delivery and tax setup before testing checkout. Use the local payment simulator only with synthetic orders.

In the root `.env`, **edit the existing entries** to enable the flows you need. The key generator in step 3 already creates the webhook and delivery OTP secrets.

```dotenv
APP_ENV=local
COMMERCE_CHECKOUT_ENABLED=true
CHECKOUT_PAYMENT_PROVIDER=local
ASSISTED_CHECKOUT_ENABLED=true
ASSISTED_SMS_LOCAL_ENABLED=true
```

To exercise pay at door, replace `STORE_UUID` in the following JSON arrays with the actual UUID. Leave either array empty to keep that flow disabled. You can find local store IDs with `docker compose exec -T db psql -U whitecloud -d whitecloud -c "SELECT id, name, is_active FROM stores;"`.

```dotenv
CUSTOMER_PAY_AT_DOOR_STORE_IDS=["STORE_UUID"]
ASSISTED_PAY_AT_DOOR_STORE_IDS=["STORE_UUID"]
```

Apply root environment changes by recreating the application containers. Restart the Next.js development server separately if you edited `.env.local`.

```powershell
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --force-recreate api worker beat
```

1. In the customer app, select the covered address, add a published product and check the delivery slot and total.
2. Place a test order using pay at door or the simulated hosted payment. For a hosted payment, after creating a payment attempt, run `docker compose exec -T api python -m scripts.local_pay ATTEMPT_UUID --outcome CAPTURED` with that test attempt's UUID. See [the simulator](backend/scripts/local_pay.py) for other outcomes.
3. Check the order in Admin Web. Pick and pack as the assigned staff member, then use the Rider workspace for delivery. Check Mailpit for test delivery codes.
4. To test assisted orders, sign in as Call Desk Agent and use the phone number registered in the customer app. Check that an unfinished session can be cancelled before placing an order.

Firebase, live SMS, payment gateway credentials and AI extraction keys are optional for the above setup. See [Firebase push](docs/runbooks/FIREBASE_PUSH_SETUP.md), [messaging](docs/runbooks/transactional-messaging.md) and [barcode and label providers](docs/runbooks/ingestion-providers.md) for separate integrations.

### 9. Restart, update and test

**Daily startup** — Start Docker Desktop, then run these commands from the repository root. Save local edits before pulling. If a pull fails, resolve it before continuing. Repeat each client's dependency installation when its lockfile changes.

```powershell
git status -sb
git pull --ff-only
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --wait db redis minio mailpit
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --build api
docker compose exec -T api alembic upgrade head
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d --build worker beat
docker compose ps
```

Restart Admin Web and Flutter using steps 5 and 7. Skip account creation. To stop, use `q` in Flutter, Ctrl+C in Next.js and `docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml down` at the root. This keeps the development database and media volumes. **Never use `down --volumes` on the development project if you want to keep your data.**

**Run checks** — Use the dedicated [test Compose file](docker-compose.test.yml) on every backend test command. It uses a separate PostgreSQL database and Redis. Run the following blocks from the repository root.

```powershell
docker compose -f docker-compose.test.yml build test
docker compose -f docker-compose.test.yml run --rm test
docker compose -f docker-compose.test.yml down
```

```powershell
cd apps/admin-web
bun run contract:check
bun run typecheck
bun run lint
cd ../customer-app
flutter analyze --no-pub
flutter test --no-pub
cd ../staff-app
flutter analyze --no-pub
flutter test --no-pub
```

### Troubleshooting

| Symptom | First check |
| --- | --- |
| Docker reports an engine or named pipe error | Start Docker Desktop in Linux container mode. Confirm `docker version` shows a server. |
| Build fails downloading packages or the model | Check connectivity to package registries and the model host. Retry the failed build after resolving proxy or network issues. |
| A port is already in use | Check `docker compose ps` and other local services. Free the conflicting port or update both sides of the affected connection. |
| API unavailable or uploads fail | Run `docker compose logs --tail=100 api minio`. Check the S3 user, secret and endpoint. Restart the API after storage is ready. |
| Admin login loops or session errors | Verify the exact browser origin, Redis overlay and session key. Run `docker compose exec -T redis redis-cli ping` and expect `PONG`. |
| Authenticator code rejected | Sync the device clock, wait for a fresh code and check the account. Keep the original MFA encryption key when using an existing database. |
| OTP missing | Check Mailpit, the local SMS provider, template names and OTP secrets. Recreate the containers after root environment edits. |
| Phone cannot log in | Open `/health/live` on the device using its configured API host. Check the emulator alias or USB mapping and rebuild after changing a Dart define. |
| No store, products or delivery slots | Check store activation, address coverage, released stock, current prices, enabled listings, operating hours and capacity windows. |
| Background work is stalled | Check `docker compose logs --tail=100 worker beat` and confirm one scheduler is running. |

When asking a teammate for help, include the failing command, your OS and a redacted error. Remove keys, phone numbers, OTPs and authorization headers first.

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

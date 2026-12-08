# White Cloud local system integration

Run these commands in Windows Command Prompt from a local checkout. The application ports bind to loopback. PostgreSQL stays on the Compose network. The Admin overlay exposes Redis only on loopback.

## Development stack

Copy the template on first setup. Configure the existing `.env` with local S3 credentials matching the `minio` service and exact CORS origins `http://127.0.0.1:3001,http://127.0.0.1:3002`. Keep live provider settings disabled. Generate the required local Staff MFA key using the project's existing [development setup](local-development.md).

```cmd
if not exist .env copy .env.example .env
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d db redis minio
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml run --rm api alembic upgrade head
docker compose -f docker-compose.yml -f docker-compose.admin-dev.yml up -d api worker beat
curl.exe --fail http://127.0.0.1:8000/health/live
curl.exe --fail http://127.0.0.1:8000/health/ready
```

In the local S3 console at `http://127.0.0.1:9001`, create the bucket named by `S3_BUCKET` if it is missing. Keep the bucket private. The application connects to `S3_ENDPOINT_URL` on the Compose network. Preserve the named development volumes when stopping services.

Use one terminal per app. Both Flutter clients target the same versioned FastAPI service.

```cmd
cd apps\customer-app
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 3001 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

```cmd
cd apps\staff-app
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 3002 --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

For an Android emulator, run `adb reverse tcp:8000 tcp:8000` and use the same API origin. Use JDK 17 for the Android build. Run `flutter doctor -v` to verify the Java executable Flutter selects before building.

```cmd
cd apps\admin-web
bun install --frozen-lockfile
if not exist .env.local copy env.example.txt .env.local
```

In `.env.local` set `ADMIN_API_ORIGIN=http://127.0.0.1:8000`, `ADMIN_APP_ORIGIN=http://127.0.0.1:3033` and `ADMIN_SESSION_REDIS_URL=redis://127.0.0.1:6379/3`. Set `ADMIN_SESSION_KEY` to a locally generated 32-byte key encoded as 64 hexadecimal characters. Run `bun run dev --hostname 127.0.0.1 --port 3033`. Visit the exact Admin origin and enroll the first Super Admin using the Staff operator procedure. The repeatable acceptance stack supplies synthetic OTPs, hosted capture and delivery proof without live credentials. [Admin setup](admin-web.md)

## Disposable acceptance stack

Run from the repository root. Use the same Compose files and project name for the stack and fixture. `SYSTEM_COMPOSE` is a Command Prompt environment variable that supplies those arguments.

```cmd
set "SYSTEM_COMPOSE=-p white-cloud-system -f docker-compose.test.yml -f docker-compose.system-test.yml -f docker-compose.admin-test.yml"
docker build -t white-cloud-api backend
docker compose %SYSTEM_COMPOSE% up -d --wait db-test redis-test storage-test
docker compose %SYSTEM_COMPOSE% run --rm --no-deps test alembic upgrade head
docker compose %SYSTEM_COMPOSE% up -d --no-deps api-test worker-test beat-test
docker compose %SYSTEM_COMPOSE% run --rm --no-deps -e WHITE_CLOUD_SYSTEM_E2E=true test python -m pytest -q tests/system_services_check.py
curl.exe --fail http://127.0.0.1:18045/health/live
docker compose %SYSTEM_COMPOSE% run --rm --no-deps --publish 127.0.0.1:18046:8000 -e WHITE_CLOUD_STAFF_E2E=true -e WHITE_CLOUD_SYSTEM_E2E=true test python -m pytest -qs tests/staff_operational_live_fixture.py
```

The service check initializes the isolated bucket and checks storage and worker connectivity. The network fixture on `18046` gives all three clients one FastAPI process and one scenario dataset. The service stack on `18045` serves the migrated test environment. Wait for `http://127.0.0.1:18046/health/live` to return `ok`. Launch an isolated Chromium profile with CDP on `9333`. Set Admin API origin to `http://127.0.0.1:18046`, Admin app origin to `http://127.0.0.1:3033`, and Redis URL to `redis://127.0.0.1:16391/3`. Use a fresh local session key.

From `apps/admin-web`, run `bun run build` and `bun run start --hostname 127.0.0.1 --port 3033`. Run the following three checks together, one in each client directory. They exercise setup, product publication, one continuous order and an escalated support refund. Start a fresh network fixture for each coordinated run. The identities, one-time codes and stage signals belong to the fixture.

```cmd
rem apps\customer-app
flutter test --no-pub --dart-define=SYSTEM_E2E=true --dart-define=E2E_API_ORIGIN=http://127.0.0.1:18046 tool/customer_api_live_test.dart
```

```cmd
rem apps\staff-app
flutter test --no-pub --dart-define=SYSTEM_E2E=true --dart-define=STAFF_E2E_ORIGIN=http://127.0.0.1:18046 tool/staff_operational_live_test.dart
```

```cmd
rem apps\admin-web
set "WHITE_CLOUD_SYSTEM_E2E=true"
bun test ./scripts/system-order-check.ts
```

For scenario runs (`D`, `E`, `F`, `G`, `H`, `I`, `K`, `L`), start a fresh network fixture (`docker compose %SYSTEM_COMPOSE% run --rm --no-deps --publish 127.0.0.1:18046:8000 ...`) after flushing disposable test Redis DB `0` and DB `3` (`docker exec white-cloud-system-redis-test-1 redis-cli -n 0 FLUSHDB` and `-n 3 FLUSHDB`) so repeated OTP and Admin browser sessions stay isolated:

- Scenario `D` (assisted checkout): pass `-e WHITE_CLOUD_ASSISTED_E2E=true` to the fixture, `--dart-define=ASSISTED_E2E=true` to both Flutter clients and `set "WHITE_CLOUD_ASSISTED_E2E=true"` for Admin.
- Scenarios `E`, `F`, `G`, `H`, `I`, `K`, `L`, `M`, and `N`: set `WHITE_CLOUD_SYSTEM_SCENARIO` for the fixture and Admin. Set `SYSTEM_SCENARIO` using `--dart-define` for both Flutter clients. Run one mode at a time.

### Populated worker and fault modes

M requires a fresh migrated disposable database with zero stores in its public schema. The actual worker, Beat and fixture share that schema. Use a fresh disposable `white-cloud-system` project as documented above. Run N in the same named project after M. N stops and restarts this project's database, Redis, storage and worker containers. Its database and bucket are temporary. The script runs Docker commands from the Admin test process.

```cmd
set "WHITE_CLOUD_SYSTEM_SCENARIO=M"
docker compose %SYSTEM_COMPOSE% run --name white-cloud-system-fixture --rm --no-deps --publish 127.0.0.1:18046:8000 -e WHITE_CLOUD_STAFF_E2E=true -e WHITE_CLOUD_SYSTEM_E2E=true -e WHITE_CLOUD_SYSTEM_SCENARIO=%WHITE_CLOUD_SYSTEM_SCENARIO% test python -m pytest -qs tests/staff_operational_live_fixture.py
```

Launch all three client checks against this fixture. Append `--dart-define=SYSTEM_SCENARIO=M` to the Flutter commands above. In the Admin terminal set both `WHITE_CLOUD_SYSTEM_E2E=true` and `WHITE_CLOUD_SYSTEM_SCENARIO=M` before running the Bun test. For N substitute `N` in all four terminals. Other Admin modes are intentionally skipped in each filtered run. If `3033` is occupied, use another loopback port and set `WHITE_CLOUD_TEST_ADMIN_ORIGIN` to the same value as `ADMIN_APP_ORIGIN`.

Check that the expected fixture owns port `18046` before executing either mode. The ordinary API has no coordination routes. Run `docker compose %SYSTEM_COMPOSE% run --rm --no-deps test pytest -q tests/test_acceptance_isolation.py` to verify this boundary with all fixture flags enabled.

### Native Android checks

Use an isolated emulator profile and JDK 17. Select the debug APK for the emulator's ABI. The sign-off emulator used API 36.1 and a separate 8 GB data partition. An already initialized profile with limited disk space may need a separate test profile.

```cmd
adb devices
adb -s emulator-5566 reverse tcp:18046 tcp:18048
adb -s emulator-5566 install -r apps\customer-app\build\app\outputs\apk\debug\app-x86_64-debug.apk
adb -s emulator-5566 shell am start -W -n com.whitecloudsupermarket.customer/.MainActivity
```

Replace the emulator serial with the one from `adb devices`. Build using the loopback API origin `http://127.0.0.1:18046`. The reverse rule above connects it to a Customer fixture published on laptop port `18048`. For Staff, reverse the same emulator port to the published Staff fixture port and launch `com.whitecloudsupermarket.staff/.MainActivity`. The opt-in `WHITE_CLOUD_NATIVE_E2E=true` grants the two test fixtures a longer verification window. The Staff operational fixture seeds one confirmed order for the Picker when native mode runs without `WHITE_CLOUD_SYSTEM_E2E`. Close fixtures with their respective `/__customer_test__/completed` and `/__staff_test__/completed` endpoints after the checks. Run standalone fixture startup against separate test databases or initialize the shared PostgreSQL extension before starting fixtures concurrently.

```cmd
docker compose -p white-cloud-signoff-native -f docker-compose.test.yml run --rm --publish 127.0.0.1:18049:8000 -e WHITE_CLOUD_STAFF_E2E=true -e WHITE_CLOUD_NATIVE_E2E=true test python -m pytest -qs tests/staff_operational_live_fixture.py
adb -s emulator-5566 reverse tcp:18046 tcp:18049
```

Use the actual app to open an issued, synthetic invoice and linked credit note. Use Android's Print preview to compare the totals with the backend and check glyph rendering. Choose **Save as PDF**, save into the disposable Downloads, and open the exported file with a PDF viewer. Open the share chooser without selecting an external destination. Capture only synthetic evidence.

For the separate full Admin browser regression with a second process on `3034`, follow the two-instance procedure. When finished, stop only the named disposable project with `docker compose %SYSTEM_COMPOSE% down`. [Admin browser verification](admin-web.md) · [Integration tracker](../clients/phase-3-4-integration-tracker.md)

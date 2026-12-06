# White Cloud Supermarket Customer app

The customer application uses the existing Flutter, Riverpod, GoRouter and Dio starter and the White Cloud v1 backend. The official logo and shared color tokens are generated from `packages/brand` at the repository root.

## Run locally

Start the backend using the repository's local development runbook. Then run these commands from this directory.

```powershell
flutter pub get --enforce-lockfile
flutter run --dart-define-from-file=config/dev.example.json
```

The example targets the Android emulator's host alias. For Chrome use `flutter run -d chrome --web-hostname localhost --web-port 3000 --dart-define=API_BASE_URL=http://localhost:8000` so the development origin matches the existing backend CORS configuration. Builds outside the development flavor require an HTTPS API origin. The Android debug manifest allows HTTP only for loopback and the emulator host alias.

Customer login requires a configured SMS sender. The isolated integration fixture below uses the backend test sender and the local payment adapter. The local adapter returns a simulated hosted URL and awaits a signed test event.

## Verify

```powershell
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub --dart-define-from-file=config/dev.example.json
flutter build web --no-pub --dart-define=API_BASE_URL=http://localhost:8000
```

Use a JDK supported by the existing Gradle wrapper. On Windows, if Flutter selects an incompatible Android Studio JDK, run the wrapper with JDK 17 through the current shell and pass the encoded API build define. The [implementation report](../../docs/clients/customer-app-implementation-report.md) records the verified commands and results.

## Live wire test on isolated local services

Start the fixture from the repository root.

```powershell
docker compose -p white-cloud-customer-wire -f docker-compose.test.yml run --rm --publish 127.0.0.1:18031:8000 -e WHITE_CLOUD_CUSTOMER_E2E=true test python -m pytest -qs tests/customer_app_live_fixture.py
```

After it reports ready, run this command from the customer app directory.

```powershell
flutter test --no-pub --dart-define=E2E_API_ORIGIN=http://127.0.0.1:18031 tool/customer_api_live_test.dart
```

The fixture uses its own test PostgreSQL and Redis and exposes its controls only on the explicitly published loopback port. It stops on successful completion or after three minutes. The app's test directory uses recorded HTTP fixtures. Consult the [API integration guide](../../docs/clients/api-integration-guide.md) and [brand guidelines](../../docs/design/brand-guidelines.md) for the references used by the app.

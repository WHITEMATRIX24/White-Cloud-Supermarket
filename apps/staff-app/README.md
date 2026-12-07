# White Cloud Staff

Flutter workspace for authorized White Cloud Supermarket staff. It uses the Phase 2 Staff APIs, separate secure credentials, and the shared White Cloud brand package.

## Run locally

Use a staff account provisioned for the target environment. The app derives its available workspaces from `GET /v1/staff/auth/me`.

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

The command targets the Android emulator’s host bridge. Debug builds allow cleartext only on the local development addresses. Staging and production require the appropriate HTTPS API origin. Keep local configuration and credentials outside Git.

```powershell
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub
flutter test --no-pub
```

The [Staff implementation report](../../docs/clients/staff-app-implementation-report.md) describes the contracts, isolated integration fixture, platform checks, and remaining acceptance work. The starter's upstream license remains in [LICENSE](LICENSE).

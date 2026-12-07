# Phase 3.2 Staff application implementation

## Local implementation checkpoint

The Staff app now signs in against the verified Phase 2 API and presents work from the active server-issued assignment. The checkout, inventory, dispatch, payment, and proof transitions remain in the backend. The Customer checkpoint at `5f7808a` remains the baseline for the Customer app.

| Workspace | Integrated surfaces |
| --- | --- |
| Staff access | Branded splash, username and password, optional authenticator input in the same login request, secure session restore, rotating tokens, logout, store and role selection, profile, and About. |
| Receiver | Native scanner and manual GTIN or internal identifier, server barcode candidates and trust tier, scoped encrypted draft queue, exact replay, draft comparison and evidence references, online label upload, configured OCR request, confirmation and conflict actions, review handoff, one-line stock receipt, stock lots, count capture and recount, and damage report. |
| Picker/Packer | Store-scoped queue, claim, allocated SKU, lot, bin and quantity, validated scan, shortage reporting and status, bag creation and item entry, seal, pack, branded bag QR preview, and authorized unpick work. |
| Rider | Assigned queue, acceptance, accepted delivery address and instructions, scanned bags, dispatch, exact cash confirmation, configured UPI session and verification, separate delivery code, and failed-delivery reason. |
| Call desk | Exact phone lookup, explicit identity and consent, authorized addresses, store catalogue and search over loaded pages, revision-checked cart edits, quote with fee and tax, read-back confirmation, hosted payment-link or pay-at-door placement, and the returned order reference and payment state. |
| Manager and Super Admin | Store-scoped Manager pick and delivery monitoring. Super Admin can see its authorized global assignment and profile. Broader administration remains in the Admin application scope. |

The route guard reads active identity and selected role. The app refreshes grants before entering an assignment and clears the previous workspace on a scope change. Data repositories use the selected store in their request path, and in-flight reads are canceled when the workspace closes. The server independently enforces store, actor, MFA, task assignment, order revision, and maker-checker rules.

## Offline and retry behavior

Only barcode-based ingestion drafts and captured count observations are stored for offline synchronization. Flutter Secure Storage keys include the API origin, Staff identity and store. Synchronization checks the current workspace and sends each original command with its original UUID and data. Count observations carry the line revision and capture time. The current count queue holds one open submission per identity and store. The app shows pending, accepted, conflict, failed, and review states. A stale count is a server observation that needs review or recount. It does not change inventory.

Receipts, approvals, inventory mutations, dispatch, payments, and delivery proof require an online response. Evidence photo bytes are selected for upload and are not saved in the offline queue. Customer addresses, phone lookups, payment images, and delivery codes are limited to the active workflow. The app keeps Customer and Staff credential namespaces separate. Indeterminate refresh rotation clears the Staff session so the old refresh token is not replayed. Operational commands retain their exact request identity for an in-session retry where the endpoint supports idempotency.

## Branding and platforms

The menu, sign-in and workspace surfaces use the shared official assets and Material theme. Native identifiers stay `com.whitecloudsupermarket.staff` and the display name is White Cloud Staff. Bag labels render the accepted server label as a QR code on white with an inset quiet zone and the official mark outside the symbol. Native printing is not implemented. Android and iOS request only the camera or photo access used by the applicable workflow and offer manual barcode entry. Staff web uses manual barcode entry. [Scanner dependency](https://pub.dev/packages/mobile_scanner).

## Implementation inventory

- `apps/staff-app/lib/features/auth/`, `core/network/` and `app/router/` contain Staff session transport, account and assignment state, and route protection.
- `features/receiving/`, `features/operations/` and `features/assisted/` contain typed contracts, API repositories and workspace screens.
- Staff ARB and generated localization, camera permissions, Gradle platform resources, and dependency lockfile cover English and Spanish UI and native integration.
- `apps/staff-app/test/`, `apps/staff-app/tool/staff_api_live_test.dart` and `backend/tests/staff_app_live_fixture.py` verify UI, transport and the opt-in isolated Staff integration.
- The [OpenAPI contract](../../contracts/openapi/v1.json) retains 173 operations and 164 paths. The isolated database reached `0022_business_operations` with 131 application tables. The backend application and migrations have no source changes in this checkpoint.

## Build and test results

| Check | Result |
| --- | --- |
| Staff Flutter | Formatting and analysis passed. All 38 unit and widget tests passed. They cover login, MFA input, credential rotation, exact request replay, scoped storage, workspace switching, picking denial, cash and OTP separation, and assisted quote placement. |
| Staff wire test | The opt-in Dart client and FastAPI fixture both passed against local PostgreSQL and Redis. |
| Backend scenario regression | All 15 focused tests passed in 44 seconds. Thirteen existing Alembic warnings were reported. These are backend tests covering authentication, ingestion evidence and replay, count review, picking and dispatch, safety hold, cash and OTP, return custody, and assisted orders. |
| Android | Debug build passed with JDK 17. The APK reported the Staff application ID and camera permission. A separate Pixel 7 emulator rendered the branded splash and sign-in, authenticated to the isolated API, and opened the assigned Receiver workspace. Denying camera permission showed manual entry, which saved a GTIN as a local draft. |
| Flutter web | Production build and Wasm compatibility check passed. |
| iOS | Checked the Staff identifier, display name, permission text and all 19 icon entries. |
| Brand and test fixture | Both brand generators passed their drift checks. Ruff passed for the Python Staff fixture. |

## Scenario evidence and remaining acceptance

| Scenario | Verification |
| --- | --- |
| A. Receiving | The Staff wire test created and read a real unverified barcode draft. Existing backend tests verified evidence confirmation, submission and separate review. The complete camera-to-receipt path still needs Staff app verification. |
| B. Fulfilment | Existing backend tests passed pick custody, packing and dispatch. The same workflow still needs a continuous Staff app run. |
| C. Delivery | Existing backend tests passed independent cash and OTP, and blocked return receipt. Staff end-to-end collection, proof and handoff remain to be verified. |
| D. Assisted order | Both payment-link and pay-at-door backend tests passed. Staff end-to-end assisted checkout remains to be verified. |
| E. Offline recovery | The Staff repository wire test verified authorized persistent draft replay, idempotency and cross-store denial using PostgreSQL and Redis. The widget and unit suites exercise workspace switching and scoped storage. Count needs Staff offline-to-server verification. |
| F. Safety exception | The backend rejected a safety-held pick. A handheld recall or stock-hold scenario still needs verification. |

The opt-in wire test uses the existing Docker PostgreSQL and Redis infrastructure. Start the fixture in one shell from the repository root.

```powershell
docker compose -p white-cloud-staff-fixture -f docker-compose.test.yml run --rm --publish 127.0.0.1:18032:8000 -e WHITE_CLOUD_STAFF_E2E=true test python -m pytest -qs tests/staff_app_live_fixture.py
```

Run the Flutter client from `apps/staff-app`.

```powershell
flutter test --no-pub --dart-define=STAFF_E2E_ORIGIN=http://127.0.0.1:18032 tool/staff_api_live_test.dart
```

## Contract gaps and remaining implementation

- Staff identity returns role codes and store IDs. The workspace selector displays those authorized IDs. Friendly store labels need a scoped read contract.
- Receiver access uses entered supplier, bin and product version references where the current API lacks suitable scoped discovery. Recent receipt and draft collection, offline label photo storage, and wider structured label capture remain outstanding.
- Picker product display uses server-provided allocation identifiers. Dedicated read contracts are needed for picking detail names, approved media, and bag and scan recovery across app restarts. The current label is a scan-ready preview.
- Rider contact phone, Rider-wide cash history, and a Rider-scoped settlement history need server contracts. The existing return receipt and reattempt endpoints require Manager delivery-monitor permission. A Receiver-only return handoff requires a contract change. Manager reattempt, return receipt, and inventory decision screens remain outstanding.
- The assisted API returns an opaque lookup session, consented addresses, and an order reference. The app shows the server result of placement. A Call-desk monitoring queue and store payment-policy discovery need scoped reads.
- Native iOS verification requires Xcode on macOS. OCR, S3-compatible private storage, delivery OTP, Dynamic UPI, and production outbound SMS require their authorized configuration and provider adapters. No live provider setup was part of this checkpoint.

The implementation covers the existing Staff contracts listed above. Phase 3.2 remains in progress until the remaining operational screens and continuous Staff acceptance scenarios are verified.

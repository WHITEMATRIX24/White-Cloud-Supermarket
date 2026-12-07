# Phase 3.1 Customer application

## MVP completion checkpoint

This checkpoint builds on the Customer implementation and the Phase 3.0 [brand guidelines](../design/brand-guidelines.md). It updates the Customer app and the isolated verification fixture. The live API contract and database schema stay at Phase 2.

| Area | Changes in this checkpoint |
| --- | --- |
| Catalogue | On a connection failure, the current catalogue view can display its loaded results if its last first-page fetch was within ten minutes. The screen shows that time and warns that prices and availability may have changed. Retry loads fresh results. A serving-store change replaces the view and its cache. The narrow header uses the official compact symbol. |
| Payments | The client reads attempt IDs, states, and expiry from the existing owned payment APIs. It only offers a cached hosted link while that attempt is open on the server and within its expiry. A failed attempt offers a fresh attempt. Uncertain creates keep their original idempotency key. Polling backs off from 10 to 30 seconds, skips reads already in progress, and restarts on foreground or manual refresh. |
| Verification | The loopback Flutter test creates an order using the OTP test sender and local hosted payment adapter. It verifies the actual order-confirmation outbox record submitted by the local SMS adapter, delivery, the branded private invoice, cross-customer invoice and order denials, and support. |

The implementation changes are in `features/shopping/{domain,data,presentation}/` and the Customer English and Spanish localization files. The widget suite and its fake transport cover offline recovery and failed payment retry. The opt-in Flutter wire test and Python fixture exercise the existing test adapters against PostgreSQL and Redis.

### Checkpoint verification

| Check | Result |
| --- | --- |
| Flutter | Clean Dart formatting and analysis. All 23 unit and widget tests passed, including catalogue loss and recovery, fresh payment after a failed attempt, and an expired reservation discovered by polling. |
| Android and web | Android debug build with JDK 17 and Flutter production web build passed. |
| End-to-end order | The Flutter wire test and the isolated Python fixture each passed against the database at `0022_business_operations`. The generated contract is still 173 operations across 164 paths. |
| Local notification regression | The existing retry and replay test passed. Ruff lint and formatting checks passed for the fixture. |

### Contract and release boundaries

- The in-memory cache covers the active catalogue view. A cold start, product detail, and all cart and order actions still require connectivity. Reconnect by retrying or pulling to refresh.
- Invoice and credit notes are readable in the app. The backend’s authenticated printable HTML is verified by the wire test. Native print, share, and download controls remain outside this checkpoint.
- The cancellation endpoint accepts the current order revision. The Customer app confirms cancellation and shows the backend outcome. Custom cancellation reasons require a contract change.
- Production SMS delivery and live hosted payment depend on provider configuration, approved templates and credentials. Release signing and iOS runtime checks still require the relevant release environment.

## Existing implementation

The existing Flutter starter now connects to the White Cloud v1 customer APIs. The backend remains at `0022_business_operations` with its 173 operations across 164 paths. This phase also added the official monochrome mark to the existing private printable invoice. Issued invoice records and the API contract are preserved.

## Screens and navigation

| Area | Implemented screens and verified contracts |
| --- | --- |
| Entry and account | Branded splash, onboarding, phone entry, OTP verification and resend, secure session restore and rotation, logout, account, About and notification preferences |
| Delivery | PIN lookup, saved address selection, create/edit, archive and default, operating and capacity state, estimated delivery fee, and address-aware cart selection |
| Discovery | Location-aware home, Categories tab with actual brand grouping, loaded-page text search, cursor-based catalogue, product detail, approved media, MRP, stock and label declarations |
| Cart and checkout | Revision-checked absolute quantities and removal, advisory totals and stale-price states, address and workload estimate, explicit current quote confirmation, paise totals, GST components and expiry handling |
| Orders and payments | Order list and detail, backend status timeline, hosted payment, pending and failed payment, expiry and late updates, cancellation, refunds, invoices and credit notes |
| Support | Own cases and conversations, new cases tied to an order and reply submission |

The bottom navigation offers Home, Categories, Cart, Orders and Account. GoRouter preserves each tab's navigation stack and guards customer resources. Public catalogue routes have a guest entry. Guest checkout and private screens lead to sign-in and resume the intended internal route. Riverpod invalidates scoped data after sign-out or store and address changes.

## Implementation inventory

- `apps/customer-app/lib/core/network/`, `core/config/`, and `features/auth/` implement the Dio API layer, same-origin bearer interceptor, coordinated refresh, encrypted token storage, and OTP screens. Request errors map to safe application messages.
- `apps/customer-app/lib/features/shopping/{domain,data,presentation}/` implements typed models, repository calls, controllers and customer pages. Read cancellation follows catalogue route and serving-store lifetimes. Retryable writes retain the same idempotency key on uncertain transport outcomes.
- The Customer app shell, localization files, tests, native Android and iOS resources, and Flutter web manifest now use White Cloud identity. Starter demo routes and their tests were removed.
- `packages/brand/` contains the original, derived marks, palette and sync commands. `backend/app/modules/invoicing/brand_invoice.png` decorates the existing private HTML renderer. The supporting developer guide is [Brand guidelines](../design/brand-guidelines.md).
- `apps/customer-app/test/`, `apps/customer-app/tool/customer_api_live_test.dart` and `backend/tests/customer_app_live_fixture.py` cover the isolated checkout and client navigation. The fixture is opt-in and publishes on loopback for the wire test.

## Design and launch decisions

The customer UI is light-first. The supplied logo retains the indigo matte, original wordmark and trademark. The customer bundle includes full, horizontal and symbol treatments plus native adaptive and launcher icons, native splash images, and web icons. Product photos come from the approved media API. Allergen fields without a captured declaration show uncertainty. The screen system uses Material 3, shared navy/turquoise tokens, borders, large text support and flexible layouts. The existing Android and iOS project identifiers use `com.whitecloudsupermarket.customer` for development. Confirm store registration and release signing before distribution.

The API exposes no server search or category-name lookup. The Categories tab therefore offers brand grouping and text search over loaded server pages. Account identity exposes only the account ID. Optional notification preferences can be written with the existing endpoint, and the client shows the saved response for the current interaction. The API exposes no read endpoint for initial preferences, notification inbox or profile updates. Hosted payment state comes from the backend. The local adapter's simulated checkout URL uses test controls in the isolated verification workflow.

Live SMS and merchant settings, approved notification templates, and release signing remain external configuration. The shared brand assets are ready for the later Staff and Admin application phases. Their screens and operational label and export templates are outside this Customer checkpoint.

## Baseline verification

| Check | Result |
| --- | --- |
| Flutter formatting, analysis and tests | Clean formatting and analysis. 22 unit and widget tests passed, including a 360 × 640 viewport with enlarged text, route guards, checkout confirmation and retry after a lost cart response. |
| Flutter to real local backend | The opt-in Dart wire test and its Python fixture both passed. The flow used PostgreSQL, Redis, the OTP test sender, a signed local payment event, delivery proof, the real invoice endpoint, notification preference writes and support replies. A second customer received scoped denials. |
| Backend regression | 196 passed, zero failed or skipped, with 181 reported warnings in 557.31 seconds. Ruff, migrations, Alembic schema comparison and the OpenAPI comparison passed. |
| Android | Debug build and Pixel 7 emulator installation and launch verified. The installed package reported `com.whitecloudsupermarket.customer` and display name `White Cloud`. The branded onboarding screen rendered on the emulator. The workstation's default JDK 25 is incompatible with the existing Gradle wrapper, so the debug build used the installed JDK 17 in the current shell. |
| Flutter web | The final build passed, including Flutter's Wasm compatibility check. Verified the branded first-run screen in Chromium at a 390 × 844 mobile viewport. |
| iOS | Checked the launch storyboard, display name and all 19 opaque icon files at their declared sizes. An Xcode build and iOS runtime check require macOS. |
| Admin baseline | Existing TypeScript and production build passed with the starter's font fallback and metadata warnings. Admin branding is a separate application gate. |
| Artwork | Verified the original file hash, generated asset consistency, and the logo and private response controls on the backend invoice print route. |

The Android fallback used these commands from `apps/customer-app/android`.

```powershell
$env:JAVA_HOME = 'C:/Program Files/Eclipse Adoptium/jdk-17.0.20.101-hotspot'
$define = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('API_BASE_URL=http://10.0.2.2:8000'))
.\gradlew.bat :app:assembleDebug "-Pdart-defines=$define"
```

The checkpoint remains local. The working tree and the verification report record source changes only. The APK, web build and temporary browser and emulator captures are generated artifacts.

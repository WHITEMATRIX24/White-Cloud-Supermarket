# Phase 3.2 Staff application implementation

The Staff application uses the verified Phase 2 business rules and the Phase 3.0 White Cloud theme. The local checkpoint covers Receiving, Picker/Packer, Rider, Call-desk Agent and operational Manager screens. The Customer release remains at its independently verified checkpoint. [Phase 3 tracker](phase-3-progress.md)

## Delivered workflows

| Workspace | Screens and behavior |
| --- | --- |
| Staff access | Real Staff sign-in, role-required MFA, protected token rotation and authorized workspaces with store name, code and active status. |
| Receiving | Barcode lookup and manual entry, durable draft creation, draft history and correction, structured product and label declarations, selected evidence confirmation, separate review and submission, searchable supplier, category, tax, bin and immutable version selectors, receipt review and history, blocked return handoff, stock lots and offline count observations. |
| Picker/Packer | Human-readable allocation detail and published product images, saved scans and bag contents, shortage and safety status, physical unpick, pack resumption, and branded accepted-label preview and printable PDF export. |
| Rider | Assignment, current attempt, authorized contact action, bag scanning, dispatch, separate cash or configured UPI verification and delivery OTP, collection and settlement summaries, failed attempts, reattempt and return status. |
| Call desk | Exact-phone lookup, audit-backed consent, authorized addresses, cart recovery, fresh quote and customer read-back, store payment policy and limits, assisted placement, and agent-scoped monitoring of sessions, order state, payment-link state and collection. |
| Manager | Scoped pick, shortage and delivery monitoring, eligible reattempt approval, returned bag review and guarded closure, inventory exceptions and acknowledgement, count review and inventory request decisions. |

## Backend and data

The Staff identity, pick task detail and Rider delivery detail responses have additive fields. Nine operations were added across seven new paths and two existing resources. These cover Receiver search and recent receipt history, authored draft history, return bag lookup, Manager return review, own Rider cash settlements, and Call-desk policy, monitoring and recovery. Receiver handoff uses the existing receipt submission permission. The same store, assignment, MFA, maker-checker and custody guards continue to govern the underlying operations. [API integration guide](api-integration-guide.md) · [Security and permissions](../architecture/security-and-permissions.md)

The snapshot has **182 operations across 171 paths**. PostgreSQL reached migration `0022_business_operations` with **131 application tables**. Alembic detected no schema drift. This change adds no migration. [OpenAPI](../../contracts/openapi/v1.json)

## Native label retention and replay

The native camera writes photos to app-private encrypted files, with AES-GCM authentication bound to origin, Staff identity, store, draft, category, timestamp and checksum. Secure Storage holds the encryption key and small queue metadata. The queue has room for 12 files of up to 8 MiB each. The picker’s app-cache camera file is removed after normal capture handling. Photos that have been acknowledged and attached are removed from the private queue. Interrupted writes are cleaned after the next sync attempt. Rejected and conflicting items stay encrypted for review. The user must be signed into the originating workspace to synchronize them. The durable command keys, original revision and evidence ID allow an accepted upload or attachment to be replayed after an uncertain response. Offline work never commits physical custody, approves catalogue decisions, dispatches stock or takes payment.

## Continuous Staff client acceptance

The five extended Dart tests exercise all seven scenarios through real Staff sessions. The isolated FastAPI fixture uses PostgreSQL and Redis, a deterministic private storage adapter and a fixture delivery OTP sender. Catalogue approval and return review use an independent Manager session with real MFA. The fixture OTP control exists only in the opt-in local test server.

| Scenario | Verified outcome |
| --- | --- |
| A. Receiving | Looked up a barcode, created a draft, uploaded and attached label and product evidence, confirmed fields, submitted, and passed independent approval. Searched for the exact approved version and received two units. Receipt and lot reads both recorded blocked custody. |
| B. Picking and packing | Claimed a confirmed order, recorded the SKU, lot and bin scan, packed the accepted scan in a bag, recreated the client repository, restored the server bag and scan, sealed and packed. |
| C. Rider delivery | Assigned and accepted Rider work, checked contact scoping, scanned and dispatched the bag, rejected an incorrect amount and collected exact cash once, exposed the proof exception, then verified delivery OTP. Checked physical deduction, persisted payment and proof, and Rider settlement. |
| D. Assisted ordering | Looked up an exact phone, captured consent, selected an address, edited and recovered the cart, read back the fresh quote, placed a pay-at-door order and monitored its order and collection state. The hosted SMS placement and payment-link processing are also covered by backend regression. |
| E. Offline recovery | Persisted a draft and encrypted native label photo, recreated the client-side queue, denied a different identity and store, replayed draft creation, and dropped an accepted attachment response. The next sync reused its original key, confirmed a single attachment and deleted the encrypted file. A retained count submitted after a stock transfer was marked stale and sent for recount. |
| F. Safety exception | Recorded a recall against picked stock through the authenticated Manager inventory contract, verified dispatch was blocked, ran reconciliation, and completed the assigned physical unpick. |
| G. Failed delivery and returns | Dispatched, failed delivery, obtained a Manager reattempt, failed again, and handed the bag to the authorized Receiver. Confirmed separate Manager disposition, voided the uncollected pay-at-door amount on closure, retained stock in blocked custody and verified the second attempt caused no repeat deduction. |

## Verification

| Check | Result |
| --- | --- |
| Staff Dart formatting and Flutter analysis | Passed. No analyzer issues. |
| Staff Flutter unit and widget tests | 38 passed, 0 failed, 0 skipped. |
| Staff sign-in and exact draft replay wire test | 1 passed, 0 failed, 0 skipped. Its independent backend fixture also passed. |
| Extended Staff Dart wire tests | 5 passed, 0 failed, 0 skipped. The opt-in backend fixture passed independently. |
| Backend regression | 196 passed, 0 failed, 0 skipped, with 181 dependency and migration warnings. |
| Customer Flutter regression | 23 passed, 0 failed, 0 skipped. |
| Backend formatting and lint | Ruff lint passed and all 225 files checked by Ruff matched its formatter. |
| Database and OpenAPI | Migration head, 131 application tables, Alembic schema comparison and exact OpenAPI comparison passed. |
| Android | JDK 17 debug build, installation and launch passed. The isolated Pixel 7 rendered the official marks, signed into a fixture account, showed Pilot store and its authorized Receiver role, saved a manual GTIN draft, and used the Android camera to queue one photo. The emulator confirmed the encrypted file under app-private storage. |
| Flutter web | Production build passed and its Wasm compatibility dry run succeeded. |
| Branding | Both shared asset drift checks passed, including all 17 foreground contrast pairs. Staff workspaces and exported bag labels use the official central logo. |

### Reproducing the extended Staff workflow tests

Start the isolated fixture from the repository root. Wait for the loopback service to answer `/health/live` before running Flutter. The fixture exits after the Dart suite signals completion.

```powershell
docker compose -p white-cloud-staff-operations -f docker-compose.test.yml run --rm --publish 127.0.0.1:18033:8000 -e WHITE_CLOUD_STAFF_E2E=true test python -m pytest -qs tests/staff_operational_live_fixture.py
```

From `apps/staff-app` run the repository wire suite.

```powershell
flutter test --no-pub --dart-define=STAFF_E2E_ORIGIN=http://127.0.0.1:18033 tool/staff_operational_live_test.dart
```

## Decisions and release dependencies

- Store status reflects the active flags on the store and legal entity. Receipt and draft history are bounded recent lists.
- A receipt is reviewed one product-version line at a time in Staff. The underlying API supports multi-line submissions.
- Bag labels export a standard printable PDF with the official mark and accepted QR data. Physical printer compatibility and iOS runtime remain hardware-dependent. Web uses manual barcode input and online evidence upload.
- Live SMS, production OCR, production private object storage, and merchant activation for hosted payment or Dynamic UPI require configured providers. Local acceptance used deterministic adapters and actual backend state transitions.
- Production deployment and the separate Admin Web phase have their own acceptance and release scope.

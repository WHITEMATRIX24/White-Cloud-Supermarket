# Staff Flutter application

Open Login, complete MFA where required, and use `GET /v1/staff/auth/me` to select an assigned store and an available role workspace. Store switching cancels pending reads and resets store-bound scan and task views. Guard each route with permissions from [the staff matrix](../architecture/security-and-permissions.md). The server remains responsible for every authorization and store check. If roles overlap, show only the actions permitted in the selected store. Use [the client integration guide](api-integration-guide.md) for staff refresh, retry and pagination.

All task lists show loading, empty, stale and error states. Keep draft observations on permitted screens, distinguish pending sync from accepted work, and block state transitions when offline. Retain selected tasks or typed text across a recoverable network error. Use screen-reader labels, a manual barcode path when supported, visible and audible scan feedback, text next to status colors and accessible touch targets. Show server validation near the field and reload after a revision conflict before retrying any reviewed action.

| Workspace and screen | Interaction and API dependency |
| --- | --- |
| Login and store selection | Verify password and MFA via `/v1/staff/auth/login`; restore authorized role and store assignments through `/v1/staff/auth/me`. Hide sensitive values and require fresh login after revocation. |
| Receiver barcode scanner and results | Scan or enter a barcode using `/v1/staff/ingestion/barcode-lookups`; present exact, conflicting, pending and unknown outcomes. Open the matched item or create a draft with store context. |
| Receiver ingestion draft | Create or resume through `/v1/staff/ingestion/drafts`. Track revisions and explicitly submit a complete draft for Manager review. |
| Receiver label evidence | Upload permitted files through ingestion evidence endpoints. Show file type, upload progress and rejected items. Store offline photos only in private app storage and remove their local copies after policy allows. |
| Receiver OCR and field confirmation | Request and poll an extraction, show evidence and comparison side by side, and explicitly confirm each selected value via the draft confirmations route. Handle stale extraction and conflicting fields. |
| Receiver supplier, receiving, lot and expiry | Collect approved supplier and lot identifiers, dates, quantity, disposition and required evidence. Submit receipt using `/v1/staff/receipts`; use staff inventory lots and expiry for verification. Hold unfamiliar or conflicting lot data for review. |
| Receiver counts and damage | Record observations, then submit the count or damage report through `/v1/staff/stores/{store_id}/inventory`. Review screens show expected versus observed units only where supported and permitted. |
| Receiver offline queue and conflicts | Store permitted draft payloads and evidence in an encrypted account and store queue. Re-authenticate and sync through `/v1/staff/ingestion/sync`. Compare server revision and use draft conflict resolution online. |
| Picker task queue and task | Read `/v1/fulfilment/stores/{store_id}/pick-tasks` and claim an eligible assignment. Display claimed quantities, line progress and work revision. |
| Picker SKU, lot and bin scans | Submit task `scans` with task, SKU, lot, location and quantity. Show accepted custody only after response; reject wrong lot or recalled inventory. Recover timeouts by reusing the same command key. |
| Picker short-pick and exceptions | Request the task `short-picks` action with observed units and reason. Display replacement or Manager resolution, hold the line and reload after a conflict. |
| Packer bags and labels | Create task `bags`, add scanned items, seal each bag and invoke `pack`. Label with the accepted bag identifier. Require all required lines accounted for and report sealing failures. |
| Picker unpick tasks | List task unpick work and submit validated stock return using task `unpick` actions. Show blocked or quarantined disposition from server. |
| Rider deliveries and assignment | Read `/v1/delivery/stores/{store_id}/tasks`, open assigned tasks and use `accept`. Reveal only the minimum authorized task information. |
| Rider bag scanning and dispatch | Use task `bag-scans` and `dispatch`. Show missing or recalled bag conditions and refresh task after errors. |
| Rider customer address | Present the assigned delivery address and approved contact detail from task data, with platform navigation where configured. Treat it as sensitive and expire it when assignment changes. |
| Rider payment collection | Show exact due amount. Use `cash-collection` or test-configured `upi` and verification; show server acceptance separately from proof of delivery. |
| Rider delivery OTP | Request via task `otp`; enter recipient code and submit `delivery-proof`. Handle resend and expiry, with code masked and excluded from logs. |
| Rider failed delivery and reattempt | Capture approved reason via `failure`; show reattempt or return instructions from the server. |
| Rider return handoff and cash settlement | Rider sees task return state; authorized receiver records handoff in the task `returns` route. Manager cash settlements endpoint supports review; rider-wide history needs a dedicated scoped read contract. |
| Call-desk exact phone and consent | Use `/v1/call-desk/stores/{store_id}/assisted/lookup`. Render minimum needed buyer data and capture audited consent before revealing authorized address or cart capabilities. |
| Call-desk session and address | Confirm an authorized address via assisted session `addresses` and `address`. Expired sessions require a fresh lookup and consent. |
| Call-desk search, cart and read-back | Search through public store catalogue, modify assisted session `items/{sku_id}`, obtain `quote`, read back current items, amount, fee and delivery estimate, then confirm. |
| Call-desk payment link and pay at door | Submit assisted `orders` request from the read-back quote. Display link queued or exact due amount from server. Pay at door requires store policy and consent. |
| Call-desk order monitoring | Display state and reference returned by placement; a broader queue needs scoped read access. Direct payment marking requires separate verified actions. |
| Manager actions | Launch scoped Manager views for lot and product review, counts and adjustments, order exceptions, fulfilment assignment, returns, cash and support. Reconfirm decision, current revision and reason. Use the corresponding [admin specification](admin-web-specification.md) for APIs. |

Offline work can capture drafts and observations only. Approval, receipt confirmation, lot release, inventory movement, financial confirmation, proof of delivery, cancellations and publication require server verification. Do not cache payment links, OTP values, buyer phone numbers beyond allocated workflow state, or evidence on shared storage.

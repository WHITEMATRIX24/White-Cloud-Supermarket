# Admin Next.js application

Managers select an assigned store and navigate to Catalogue, Inventory, Orders, Delivery, Support and Communications. Super Admin users can enter explicitly authorized platform configuration and select a store for scoped views. The [permissions matrix](../architecture/security-and-permissions.md) defines the enforced checks. The Next.js backend mediates requests with the authenticated staff session. The starter UI needs these screens and server actions.

Each list uses search or filters supported by the named API, with page controls driven by its declared cursor, limit or offset. For bounded endpoints, show the returned scope and use browser filters over those rows only. Preserve store, status and time filters in the URL and clear conflicting selection when changing stores. Sort by stable server keys where available. Handle loading, empty, access denied, revision conflict, disabled configuration, rate limit and unexpected errors with explicit recovery. Use table headers, keyboard-accessible dialogs and status text. A decisive action requires the reason and current revision where defined, displays its impact, and reloads after confirmation. Use the [client integration guide](api-integration-guide.md) for session handling, retry and conflict behavior.

| Module | Data, table and workflow | Access or API dependency |
| --- | --- | --- |
| Dashboard | Summary by selected store and date. Use availability and existing orders, order exceptions and inventory exceptions. A combined dashboard API would be a future dependency. | Store-scoped read. |
| Store monitoring | Show current operational availability, closure, remaining capacity and delivery windows. Filter by day and closure state using Manager store availability, closures and capacity windows. | Store-scoped read. |
| Staff management | Show identity, status and assigned stores when a protected directory endpoint exists. Identity and provisioning use the existing operator procedure. | Staff directory UI and write API are design only. |
| Role assignments | Show permissions and store scope before applying an approved assignment. Verify enforcement via the signed-in staff identity response. | Role assignment UI needs a privileged write/read API. |
| Service areas | Validate postal code and coverage using serviceability; preview current active coverage when an admin listing exists. | Configuration writes need a dedicated administration API. |
| Operating schedules | List local schedule, hours and effective date; review changes then write via `/v1/admin/stores/{store_id}/operating-schedules`. | Manager scoped read, privileged configuration write. |
| Store closures | List type, time window and effect; create or cancel closure via admin `closures`, and refresh operational availability. | Manager scoped read, privileged configuration write. |
| Catalogue management | Search public products, view Manager product revision and status and create an authorized new draft through staff catalogue revision actions. | Scoped catalogue and editorial permission. |
| Product approval queue | Filter `/v1/manager/review-queue` or ingestion drafts by available status and store. Review evidence and apply product approval action. | Scoped approval with maker/checker where required. |
| Authenticity review | Show evidence, claimed identifiers and decision history; apply product authenticity action with reason. | Scoped reviewer. |
| Lot review | Read Manager lot details; resolve hold, release or quarantine with reason via Manager lot action. | Scoped lot reviewer. |
| Evidence viewer | Read authorized ingestion evidence and approved media through scoped endpoints. Preserve MIME checks, prevent inline active content and show unavailable records. | Explicit evidence access, no public private-evidence URL. |
| Store listings | Review product listing state and publication requirements; use `/v1/manager/listings/{version_id}/{action}`. | Scoped publication permission. |
| Product pricing | Show approved and proposed prices by version and effective period, then confirm through Manager `prices/{version_id}`. | Scoped pricing permission. |
| Delivery pricing | List amount rules and effective date via Manager delivery fee rules, preview estimate and use the admin configuration action. | Scoped read, privileged write. |
| Capacity management | Tabulate policy, windows and allocations, with committed and remaining units. Publish policies or generate windows through admin routes. | Scoped read, privileged write. |
| Inventory overview | Filter staff inventory summaries and lots by SKU and review state. Drill down into lot and custody details. | Scoped inventory read. |
| Expiry dashboard | Use staff inventory expiry data by horizon; display lot quantity and expiry urgency. Open the lot review action for restrictions. | Scoped inventory read and separate release permission. |
| Stock count review | Show reported values and count state from Manager inventory counts; compare, then decide through the review action. | Scoped Manager, maker/checker. |
| Adjustment authorization | List Manager inventory requests and open the decision action with stock and reason. | Scoped Manager, maker/checker. |
| Damage and wastage | List Manager damage reports and link approved disposition or authorized staff disposal when applicable. | Scoped stock read and distinct movement permission. |
| Inventory exceptions | Filter Manager exceptions and reconciliation runs; open evidence and acknowledge with reason when allowed. | Scoped operations read and acknowledgement. |
| Order board | Use Manager store orders with available state and time filters. Include value, reservation, payment and fulfilment status, and open scoped related details. | Scoped order read. |
| Reservation exceptions | Use Manager `order-exceptions` and order details to review stale or conflicting work. Display reconciliation outcome, route to authorized resolution where applicable. | Scoped operations read and separately guarded actions. |
| Payment monitoring | Open scoped order payment view with capture, refunds and attempt information. Mask sensitive references when displayed outside the detail. | Scoped payment read. |
| Refund management | Display refundable balance and prior requests; use capture refunds or support refund with reason. Show queued, confirmed, failed and independently reviewed offline payout states. | Scoped financial permission and policy limits. |
| Pick task monitoring | Filter store pick tasks and open assignment, shortage or cancellation resolution. | Scoped fulfilment permissions. |
| Delivery monitoring | Filter store delivery tasks, open assignment, failure, return and disposition where allowed. Exclude proof secrets. | Scoped delivery permissions. |
| Rider cash settlements | List Manager store settlements, compare expected and observed amounts and review variance with reason. | Scoped financial permission and independent variance reviewer. |
| Customer support | List cases by available status, read messages, post Manager replies and update case state. Separate refund from ordinary replies. | Scoped support and distinct financial reviewer. |
| Invoices and credit notes | View invoice linked to order, issue only with approved policy, and access related credit-note operations; show sequencing and pending policy validation. | Scoped invoicing permission with privileged policy write. |
| Notifications | Filter Manager store outbox, display attempts and failure, review replay before invoking admin action, and manage approved templates separately. | Scoped outbox read, privileged replay and template write. |
| Audit logs | Drill into available scoped actions and document history for who, what and when. A cross-module audit search grid needs a read API. | Scoped history, privileged audit aggregation design. |
| Platform settings | Configure only existing publication, tax, invoice, notification and delivery policies via their explicit admin routes. Require approval evidence where applicable. | Privileged permission for each route; generic settings editor is outside this design. |

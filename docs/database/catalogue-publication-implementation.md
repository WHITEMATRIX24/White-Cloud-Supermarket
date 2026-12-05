# Catalogue approval, authenticity and publication

Implementation of the Phase 2 catalogue slice on Alembic revision `0008_catalogue_publication`. [The logical ERD](catalogue-ingestion-authenticity-erd.md) describes the later ingestion, supplier acceptance and automated review work.

## Physical ownership

```mermaid
erDiagram
    CATEGORIES ||--o| CATEGORY_PUBLICATION_POLICIES : rules
    PRODUCT_VERSIONS ||--o| PRODUCT_VERSION_ORIGINS : records_origin
    PRODUCT_VERSIONS ||--o{ PRODUCT_VERSION_CONTRIBUTORS : credits
    PRODUCT_VERSIONS ||--o{ PRODUCT_DATA_DECISIONS : reviewed
    PRODUCT_VERSIONS ||--o{ PRODUCT_AUTHENTICITY_DECISIONS : verified
    LOTS ||--o{ LOT_AUTHENTICITY_DECISIONS : verified
    EVIDENCE_OBJECTS ||--o{ EVIDENCE_BUNDLE_ITEMS : included
    EVIDENCE_BUNDLES ||--|{ EVIDENCE_BUNDLE_ITEMS : contains
    EVIDENCE_BUNDLES ||--o{ PRODUCT_DATA_DECISIONS : supports
    EVIDENCE_BUNDLES ||--o{ PRODUCT_AUTHENTICITY_DECISIONS : supports
    EVIDENCE_BUNDLES ||--o{ LOT_AUTHENTICITY_DECISIONS : supports
    STORES ||--o{ STORE_LISTINGS : publishes
    SKUS ||--o{ STORE_LISTINGS : listed
    PRODUCT_VERSIONS ||--o{ STORE_LISTINGS : pinned
    STORE_LISTINGS ||--o{ STORE_PRICE_VERSIONS : prices
```

| Owner and tables | Columns and constraints |
|---|---|
| Catalogue · `category_publication_policies` | Category PK and FK, minimum shelf life in days, expiry required, required declaration states, positive revision. |
| Catalogue · `product_version_origins`, `product_version_contributors` | Origin identifies the submitting store and predecessor for a version. Scoped FKs keep both versions on one SKU. Contributor PK is version/user. The existing immutable product and label tables retain their original identity and creator records. |
| Catalogue · `product_data_decisions` | Actor, store, immutable product version, outcome, reason, evidence bundle, request, prior decision and time. One first decision and one successor per decision. Scoped predecessor FK keeps each chain on one store and version. |
| Authenticity · `product_authenticity_decisions`, `lot_authenticity_decisions` | Separate immutable histories with the same decision metadata plus risk reasons. The lot FK covers lot, store and product version. Risk arrays must be empty for a passing decision. |
| Ingestion · `evidence_objects`, `evidence_bundles`, `evidence_bundle_items` | An object records its generated private key, MIME type, byte length, SHA-256, category, uploader, store and time. Bundles and objects share store-scoped FKs. Decisions link to the bundle in the same store. |
| Catalogue · `store_listings`, `store_price_versions` | One listing per store/SKU pins a matching immutable version, go-live intent and revision. Price versions record listing/version, half-open effective interval, integer INR paise, actor and reason. The insert trigger locks the listing and rejects overlapping intervals or a missing/exceeded MRP. Price and decision history are append-only. |
| Catalogue · `publication_commands` | Actor plus request UUID uniquely identifies a command. The same transaction commits the canonical payload fingerprint, decision, effects and response. |
| Inventory · `lots`, `store_inventory`, `stock_movements` | Reuse the existing balances and immutable ledger. The release slice adds a lot scope constraint and store/version lookup index. |

## Approval and release rules

- A store can review a version after a receipt references it, the store submits a material revision, or a submitted ingestion draft links to it. Effective product data and authenticity decisions are scoped to that store and exact version.
- A revision creates a new immutable snapshot. Existing product and label creators are recognized as contributors. Revision provenance retains predecessor contributors and adds the editor. Approval is prohibited for contributors, including privileged staff. Product authenticity also excludes the original product creator. A lot receiver cannot verify the same lot, including after a role change.
- Data approval accepts `APPROVED`, `REJECTED` and `CORRECTION_REQUESTED`. Approval and rejection are terminal on that store/version chain. A correction request can be superseded after independent review. Material changes create a new version. Approval requires reviewed label and product-image evidence.
- Product authenticity accepts verify, hold and reject actions. Lot authenticity accepts verify, hold, reject and release actions. A manual product or lot pass requires matching evidence and resolved risks. Reverification after a hold requires fresh evidence. A lot rejection is terminal in this slice. Automatic vendor, provider, OCR and Tier 1 verification are outside this implementation. Barcode validity establishes identifier format only.
- A release reads and locks the SKU, checks independent approval, product authenticity, lot verification, current supplier, category policy, exact version/label, printed MRP and shelf life, then locks the store/SKU summary followed by the lot. It moves the fully blocked quantity into sellable custody, keeps physical quantity constant and records `QUARANTINE_RELEASE` and audit events. Product and lot holds move sellable quantity to blocked custody using `QUARANTINE_HOLD` in the decision transaction.
- Reserved or picked stock returns `STOCK_RECONCILIATION_REQUIRED`. The whole hold transaction rolls back. A future handler must lock reservations and picked custody, reallocate or create shortages, invalidate dispatch, and complete the hold atomically.
- Revision `0009_product_ingestion` tracks the reason stock entered blocked custody. Release accepts receiving custody and explicitly classified authenticity holds. Damage, expiry and unclassified quantities require a separate disposition before release. See [the ingestion implementation](product-ingestion-implementation.md#evidence-holds-and-retention).
- A store/SKU can release one exact version at a time. Eligible lots must match both its label and printed MRP. This conservative rule blocks mixed-MRP and mixed-version sales. Revisit it with store operations before the pilot. The printed expiry day is unavailable. Missing expiry is accepted only where both the category and product type allow it.
- The category policy endpoint requires an MFA-verified Super Admin. Policies distinguish `CAPTURED`, `NOT_DECLARED`, `NOT_APPLICABLE` and `UNCAPTURED`. Missing or uncaptured required fields block publication. Packaged food applies its additional baseline declaration checks. The policy controls accepted states for category rules. The schema is a review mechanism for approved policy inputs.

## Publication and APIs

The public selector recomputes eligibility from PostgreSQL in a consistent snapshot. It requires active store, product and SKU, complete approved content, current verification, explicit go-live, an active price capped by the version’s MRP and positive unreserved quantity from current verified, released and unexpired lots. Catalogue data includes the customer-facing declarations only. Evidence IDs, object keys and risk facts remain on staff routes.

| Route | Access and operation |
|---|---|
| `GET /v1/catalogue`, `GET /v1/catalogue/products/{sku_id}` | Public, scoped by `store_id`. Catalogue pages use optional `after` SKU UUID and `limit`. |
| `GET /v1/manager/review-queue`, `GET /v1/manager/products/{version_id}`, `GET /v1/manager/lots/{lot_id}` | Authorized reviewers in the store. Product views include decision history heads and ineligibility reason codes. |
| `POST /v1/staff/catalogue/versions/{base_id}/revisions` | Authorized store intake actor submits material changes and preserves prior versions. |
| `POST /v1/manager/products/{version_id}/approval/{action}` | `approve`, `reject`, `request-correction`; independent approval. |
| `POST /v1/manager/products/{version_id}/authenticity/{action}` | `verify`, `hold`, `reject`; independent product verifier. |
| `POST /v1/manager/lots/{lot_id}/{action}` | `verify`, `hold`, `reject`, `release`; store scope and individual lot checks. |
| `POST /v1/manager/listings/{version_id}/{action}`, `POST /v1/manager/prices/{version_id}` | `enable` or `disable` listing intent, and schedule effective prices. Price intervals are bounded and immutable. |
| `PUT /v1/admin/categories/{category_id}/publication-policy` | Super Admin records category field and shelf-life rules. |
| `POST /v1/staff/ingestion/evidence`, `GET /v1/staff/ingestion/evidence/{evidence_id}` | Same-store JPEG, PNG or PDF uploads up to 8 MiB. Uploaders and authorized reviewers can download via a private, non-cacheable attachment response. |

Commands require a UUID `Idempotency-Key`. Decision commands carry the previous decision ID, including explicit null for the first decision. Listing and price commands carry the listing revision. Policy changes carry the policy revision. Error bodies use `detail.code` and `detail.reasons`. Common codes include `MAKER_CHECKER_VIOLATION`, `REVISION_CONFLICT`, `IDEMPOTENCY_CONFLICT`, `PRICE_INTERVAL_OVERLAP`, `LOT_INELIGIBLE` and `PUBLICATION_INELIGIBLE`. See the [OpenAPI snapshot](../../contracts/openapi/v1.json) for operation schemas.

## Verification and follow-through

Integration tests cover the previous-head upgrade, model drift, the empty-schema install, staff scope, creator and contributor exclusions, policy changes, missing evidence and labels, lot expiry and label mismatch, concurrent release and retries, immutable stock movements, pricing caps and overlap, publication, quarantine, failed transaction rollback, actor audit and private evidence access. Local S3 verification exercises a disposable object using authenticated and anonymous clients.

Launch policy still requires approved category field and shelf-life values, evidence retention and orphan-object cleanup, operational supplier checks, and a decision on safe cross-store review reuse and mixed-MRP stock. Publication approval requires product-image evidence. Customer display media delivery requires a separate approved asset service. These decisions leave room for reservations and recall integration without weakening the current stock gates.

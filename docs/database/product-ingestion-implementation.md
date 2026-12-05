# Product ingestion and barcode intelligence

Revision `0009_product_ingestion` extends the [catalogue model](catalogue-ingestion-authenticity-erd.md) and the [publication workflow](catalogue-publication-implementation.md). The local FastAPI OpenAPI snapshot is the typed client contract.

## Data dictionary and dependency map

```mermaid
erDiagram
    STORES ||--o{ INGESTION_BARCODE_LOOKUPS : scopes
    INGESTION_BARCODE_LOOKUPS o|--o{ INGESTION_DRAFTS : informs
    STORES ||--o{ INGESTION_DRAFTS : owns
    SUPPLIERS o|--o{ INGESTION_DRAFTS : supplies
    STORES ||--o{ INGESTION_SUPPLIER_CATALOGUE : authorizes
    SUPPLIERS ||--o{ INGESTION_SUPPLIER_CATALOGUE : provides
    INGESTION_DRAFTS ||--o{ INGESTION_DRAFT_EVIDENCE : attaches
    EVIDENCE_OBJECTS ||--o{ INGESTION_DRAFT_EVIDENCE : referenced_by
    INGESTION_DRAFT_EVIDENCE ||--o{ INGESTION_EXTRACTION_RUNS : reads
    INGESTION_EXTRACTION_RUNS o|--o{ INGESTION_OBSERVATIONS : proposes
    INGESTION_DRAFTS ||--o{ INGESTION_OBSERVATIONS : compares
    INGESTION_OBSERVATIONS ||--o{ INGESTION_CONFIRMATIONS : selected
    PRODUCT_VERSIONS o|--o{ INGESTION_DRAFTS : submitted_as
```

| Relation | Ownership and physical contract |
|---|---|
| `ingestion_barcode_lookups` | Ingestion persists normalized identifier, store, actor, request ID, outcome and an attributed provider snapshot. The draft foreign key includes the store. |
| `ingestion_provider_cache` | Ingestion caches adapter responses and short failures by store, barcode, origin and authorized adapter policy, with indexed expiration. PostgreSQL owns durable lookup provenance. |
| `ingestion_supplier_catalogue` | Ingestion owns authorized feed entries for a specific supplier, store, normalized barcode and purchase reference. Catalogue continues to own supplier identity and activity. |
| `ingestion_drafts` | Unique store and offline client UUID, stable candidate identity, optional supplier and reference, explicit state, revision, trust reasons and submitted SKU/version. Composite foreign keys pair a version with its SKU. |
| `ingestion_draft_evidence` | Joins the existing private object and the draft within the same store. Records the attaching actor and time. A draft may reference the same evidence as an independent review decision. |
| `ingestion_observations` | Append-only product and lot field values from approved and pending data, supplier feed, provider, OCR or staff capture. Records source, actor or adapter, confidence, draft revision, exact extraction where applicable and source evidence. |
| `ingestion_confirmations` | Append-only selection of an observation and supporting draft evidence by a Receiver. Records field, actor, reason, revision and time. The selected observation must belong to the same field and draft. |
| `ingestion_extraction_runs` | One outcome per draft and request UUID. References attached evidence and records adapter, actor, status and completion time. |

The migration follows catalogue publication and uses the existing evidence, immutable product and label versions, audit log, and actor-scoped command replay table. It allows an origin record without a predecessor for a newly created SKU and adds the `lots.blocked_cause` safety discriminator. Existing business records retain their IDs.

## Lookup, trust and confirmation

1. Normalize supported GTIN forms to a 14-digit identifier and preserve internal SKU text. Consult the current store-approved version first. On a miss, collect pending matches and same-store active draft references, then authorized supplier rows, GS1 gateway, open-data gateways and other licensed gateways. Keep distinct values for comparison. Unknown identifiers route to manual capture.
2. Tier 1 identifies an internally approved match without a conflicting selection. Tier 2 requires a trusted source and exact human-confirmed agreement on product name, brand, net quantity and unit, and MRP. Tier 3 covers pending, partial or conflicting matches. Tier 4 identifies manual capture with no reliable match. Trust describes the intake evidence and progresses independently of data approval, product authenticity and lot eligibility.
3. Capture observations during `CAPTURE` or `CORRECTION`. A conflict shows the competing observations. A Receiver selects the observed value against attached evidence and records a reason. A later contradictory observation reopens the conflict. Selected values can become draft submission inputs. Keep lot-specific data, including ambiguous printed dates, as provenance for later receipt entry.
4. A staff actor requests review. A Manager can request correction; an authorized staff actor can abandon an open draft. Only an assigned Receiver can submit from `REVIEW`. Submission requires confirmed name and packaged-food classification, label evidence and resolved conflicts. Missing food allergens stay `UNCAPTURED`. Catalogue’s release and approval gates still check the applicable publication policies.
5. Submission serializes on the barcode and SKU. It reuses an unchanged matched version, makes a scoped immutable revision for a material change, or creates a new product, SKU and label/version snapshot. Contributor history includes material staff observations and confirmations. Managers can find the resulting version in the existing review queue. Submission writes neither inventory movements nor balances.

## Route contract

All ingestion routes use authorized staff identity and store scope. Mutations accept a UUID `Idempotency-Key`; draft mutations also carry `expected_revision`. Error bodies use `detail.code` and `detail.reasons`. A stale device receives `409 REVISION_CONFLICT` and the current revision. An identical command replay returns its stored response.

| Route under `/v1` | Operation |
|---|---|
| `POST /staff/ingestion/barcode-lookups` | Resolve and persist candidate sources, confidence and trust reasons. |
| `POST /staff/ingestion/drafts`, `GET/PATCH /staff/ingestion/drafts/{draft_id}` | Create, fetch or capture revisioned staff fields. |
| `GET /staff/ingestion/drafts/{draft_id}/comparison` | Read source observations, human-confirmed selections and conflicts. |
| `POST /staff/ingestion/drafts/{draft_id}/evidence` | Attach an authorized private object. Uploads use the existing ingestion evidence endpoint. |
| `POST /staff/ingestion/drafts/{draft_id}/extractions`, `GET /staff/ingestion/drafts/{draft_id}/extractions/{run_id}` | Request bounded extraction and inspect outcome. The default extractor returns `DISABLED`. |
| `POST /staff/ingestion/drafts/{draft_id}/confirmations`, `POST /staff/ingestion/drafts/{draft_id}/conflicts/resolve` | Confirm a field or resolve competing observations against applicable evidence. |
| `POST /staff/ingestion/drafts/{draft_id}/workflow/{action}` | Request review, request correction, or abandon with a reason. |
| `POST /staff/ingestion/drafts/{draft_id}/submit` | Return durable review handoff, including the resulting version and whether it was created. |
| `POST /staff/ingestion/sync` | Replay a client-generated draft UUID and revisioned create or capture operation through the same commands as online clients. Upload and attach photographs separately. |
| `GET /manager/ingestion/drafts` | Scoped draft queue for review, correction and submitted records. |

## Evidence, holds and retention

The existing private evidence route accepts front/back, ingredients, nutrition, allergen, regulatory, batch/manufacture, expiry, printed MRP and purchase photographs or supporting documents. It enforces the 8 MiB limit, decodes JPEG and PNG within pixel limits, and parses PDF structure without executing or rendering it. Legacy generic evidence categories remain valid. Customer media needs its own reviewed asset record, safe delivery endpoint and publication policy. Keep private evidence keys on staff-only storage.

An S3 write can succeed before the database transaction commits. The object key is deterministic for the authorized upload command, so a retry can recover the same key. Managed cleanup must first apply an approved grace period and reconcile object metadata, decision bundles, attached evidence, draft and investigation references, and retention rules. The current slice retains abandoned drafts and provides no destructive cleanup command. Database guards preserve evidence and recorded links.

Existing blocked quantities are classified as receiving stock only when the prior receipt movement accounts for the entire pending balance. Other legacy blocks require disposition. Release accepts only receiving or explicitly classified authenticity blocks. Damage, expiry and unrelated holds require a separate reviewed disposition. Product-level holds and unspecified lot holds use the conservative unrelated category. Holds that encounter reserved or picked stock roll back, pending future reconciliation.

## Providers and verification

Read [provider configuration](../runbooks/ingestion-providers.md) before enabling a real service. The core contains an authorized supplier feed adapter, an HTTPS JSON gateway adapter, and an extractor interface. Automated Tier 1 authenticity, live vendor/OCR onboarding, Flutter offline screens, customer-facing media and consented cleanup are separate implementation work.

The PostgreSQL and Redis integration suite exercises migration compatibility, lookups and cache reuse, store scope, evidence format and access, OCR provenance, human decisions, version reuse and creation, transactional rollback, offline revision conflicts, audit attribution, and preservation of stock and approval state.

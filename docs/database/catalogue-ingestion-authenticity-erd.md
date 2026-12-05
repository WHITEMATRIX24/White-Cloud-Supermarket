# White Cloud Supermarket — Catalogue, Ingestion and Authenticity ERD

**Design stage** — Phase 2.2 · Draft 0.1. See the [implemented publication slice](catalogue-publication-implementation.md) and [product ingestion implementation](product-ingestion-implementation.md) for the physical schema and current service behavior.

**Baseline** — White Cloud Supermarket Workflow v2, sections 2, 5–7 and 19–21.

**Prerequisite** — [Identity and Platform ERD](identity-platform-erd.md) for users, roles and stores.

## 1. Module ownership

| Module | Owns | Service boundary |
|---|---|---|
| Catalogue | Categories, products, sellable SKUs, barcode mappings, versioned product and label data, approvals, supplier records, store listings and prices | Resolves approved barcode matches, provides approved product data, supplier identities and store offers, and evaluates publication eligibility. |
| Ingestion | Store-scoped drafts and revisions, provider lookup results, evidence, suggestions and human confirmations | Collects and submits evidence. Calls Catalogue to create a reviewable version and Inventory to submit a receipt. |
| Authenticity | Product-version and lot checks, decision history, and evidence references | Evaluates automatic checks, records authorized decisions and reports effective verification state. |
| Inventory | Supplier acceptance decisions, receipts, lots, bins, balances, reservation allocations and movements | Owns supplier acceptance and lot eligibility facts. Applies receipt, hold and release effects to stock in the Inventory transaction. |
| Taxation and Audit | Tax classifications in Taxation, append-only operational audit in Audit | Catalogue stores a referenced classification. Each decision calls Audit with the actor, scope, reason and record IDs. |

Relationships across modules describe logical references. Application code reads and writes through the owning service using a shared transaction where an invariant spans modules. Section 19's `product_id` on lots and store inventory resolves to the sellable SKU key in this design.

## 2. Catalogue ERD

```mermaid
erDiagram
    CATEGORIES ||--o{ PRODUCT_VERSIONS : classifies
    PRODUCTS ||--o{ SKUS : groups
    SKUS ||--o{ SKU_BARCODES : identifies
    SKUS ||--o{ PRODUCT_VERSIONS : versions
    SKUS ||--o{ PRODUCT_LABEL_VERSIONS : labels
    PRODUCT_LABEL_VERSIONS ||--o{ PRODUCT_VERSIONS : describes
    PRODUCT_VERSIONS ||--o{ PRODUCT_VERSION_CONTRIBUTORS : records
    PRODUCT_VERSIONS ||--o{ PRODUCT_VERSION_MEDIA : displays
    PRODUCT_VERSIONS ||--o{ PRODUCT_DATA_DECISIONS : receives
    TAX_CLASSIFICATIONS ||--o{ PRODUCT_VERSIONS : classifies
    STORES ||--o{ STORE_LISTINGS : hosts
    SKUS ||--o{ STORE_LISTINGS : lists
    PRODUCT_VERSIONS o|--o{ STORE_LISTINGS : pins
    STORE_LISTINGS ||--o{ STORE_PRICE_VERSIONS : prices
    PRODUCT_VERSIONS ||--o{ STORE_PRICE_VERSIONS : caps
    SKUS ||--o{ LOTS : stocked_as
    SUPPLIERS ||--o{ LOTS : sources
    PRODUCT_VERSIONS ||--o{ LOTS : received_as
    PRODUCT_LABEL_VERSIONS ||--o{ LOTS : printed_on
```

The product groups related variants. The SKU identifies a fixed sellable pack or variant. A version freezes the material product fields and references an exact label version. Each lot records both the product data version used at receipt and the label version observed on the pack. A listing pins the version shown to the customer for that store and SKU.

| Entity | Key fields and constraints |
|---|---|
| `categories` | `id`, unique `code`, `name`, optional `parent_id`, `status`. Category policy supplies the required field set and shelf-life threshold. Policy schema and ownership of its configuration are finalized with Inventory and Taxation. |
| `products` | `id`, `created_by`, timestamps, status. Groups SKUs for merchandising and preserves the original creator. |
| `skus` | `id`, `product_id`, unique `sku_code`, status. Stable identity for catalogue, inventory and ordering. |
| `suppliers` | `id`, unique `code`, name and status. Provides a stable supplier identity to Inventory and Authenticity. |
| `sku_barcodes` | `id`, `sku_id`, `scheme`, `normalized_code`, `created_at`, `retired_at`. Treat codes as strings. Normalize supported GTINs to a single representation after validating length and check digit. Enforce one active SKU per scheme and normalized code. Retain retired mappings for traceability. |
| `product_versions` | `id`, `sku_id`, version number, `label_version_id`, `category_id`, `tax_classification_id`, item name, brand or explicit unbranded status, variant, net quantity and unit, `mrp_paise`, `created_by`, `created_at`. Unique `(sku_id, version)`. Only a same-SKU label reference is valid. Store a new version for a material correction, with the prior version retained. Required fields may be incomplete in a draft, with validation at review and publication. |
| `product_label_versions` | `id`, `sku_id`, version number, packaging/food classification, ordered ingredients, nutrition values and units as printed, nutrition basis and serving size, declared %RDA, declared allergens, separate may-contain statement, veg/non-veg mark, FSSAI licence, manufacturer/packer/importer, origin, storage, shelf-life statement and consumer care contact. Unique `(sku_id, version)`. Link to the source draft revision for confirmations and evidence. |
| `product_version_contributors` | `product_version_id`, `user_id`, contribution type and timestamp. Record all material contributors to the reviewed version, including submitted receiver data and manager corrections. Carry their provenance forward when a correction derives from a pending version. |
| `product_version_media` | `id`, `product_version_id`, object reference, purpose and display order. Use a controlled catalogue media reference. Access to customer-facing media is governed by the listing, with staff evidence accessed through Ingestion. |
| `product_data_decisions` | `id`, `product_version_id`, review store context, decision, `actor_user_id`, reason, timestamp, optional prior decision. Append decision history for `REQUEST_EVIDENCE`, `APPROVE`, `HOLD` and `REJECT`. Require a reason for holds and rejections. Track one effective decision per version with transactional updates. |
| `store_listings` | `id`, `store_id`, `sku_id`, optional `product_version_id`, go-live flag, actor and timestamp. Unique `(store_id, sku_id)`. Enabling go-live requires a version for this SKU and a passing publication gate. Treat the flag as intent and reevaluate eligibility on each relevant read or write. |
| `store_price_versions` | `id`, `listing_id`, `product_version_id`, `selling_price_paise`, effective interval, `set_by`, reason and timestamp. Use integer paise with nonnegative amounts. Permit one effective price per listing at any instant and enforce the cap against the pinned version's MRP. A version switch and its effective price are validated together. |

Represent declaration capture explicitly with `CAPTURED`, `NOT_DECLARED`, `NOT_APPLICABLE` and `UNCAPTURED` per applicable field or declaration group. A captured value requires human confirmation from evidence. `NOT_DECLARED` records a human-confirmed absence on the label and passes only where category policy permits it. `NOT_APPLICABLE` also follows category policy. Keep ingredients in printed order and preserve the units and basis of each nutrition entry. The customer-facing display preserves the distinction between a missing declaration and a declaration of absence. The policy owner will confirm the launch field list and acceptable declaration states during the compliance review.

## 3. Ingestion and authenticity ERD

```mermaid
erDiagram
    STORES ||--o{ INGESTION_DRAFTS : scopes
    INGESTION_DRAFTS ||--o{ INGESTION_DRAFT_REVISIONS : revises
    INGESTION_DRAFT_REVISIONS ||--o{ LOOKUP_RESULTS : records
    INGESTION_DRAFT_REVISIONS ||--o{ INGESTION_EVIDENCE : attaches
    INGESTION_DRAFT_REVISIONS ||--o{ FIELD_SUGGESTIONS : collects
    INGESTION_DRAFT_REVISIONS ||--o{ FIELD_CONFIRMATIONS : confirms
    LOOKUP_RESULTS o|--o{ FIELD_SUGGESTIONS : suggests
    INGESTION_EVIDENCE o|--o{ FIELD_SUGGESTIONS : supports
    FIELD_SUGGESTIONS o|--o{ FIELD_CONFIRMATIONS : informs
    INGESTION_DRAFT_REVISIONS o|--o{ PRODUCT_VERSIONS : originates
    INGESTION_DRAFT_REVISIONS o|--o{ PRODUCT_LABEL_VERSIONS : documents
    PRODUCT_VERSIONS ||--o{ PRODUCT_AUTHENTICITY_DECISIONS : receives
    LOTS ||--o{ LOT_AUTHENTICITY_DECISIONS : receives
    PRODUCT_AUTHENTICITY_DECISIONS ||--o{ PRODUCT_AUTHENTICITY_EVIDENCE : cites
    LOT_AUTHENTICITY_DECISIONS ||--o{ LOT_AUTHENTICITY_EVIDENCE : cites
    INGESTION_EVIDENCE ||--o{ PRODUCT_AUTHENTICITY_EVIDENCE : backs
    INGESTION_EVIDENCE ||--o{ LOT_AUTHENTICITY_EVIDENCE : backs
```

| Entity | Key fields and constraints |
|---|---|
| `ingestion_drafts` | `id`, `store_id`, `created_by`, client draft UUID, lifecycle and timestamps. Deduplicate offline creation by `(store_id, client_draft_id)`. Use expected revision checks on writes so a stale upload surfaces a conflict. |
| `ingestion_draft_revisions` | `id`, `draft_id`, revision number, actor, raw scan, barcode scheme and normalized identifier when supported, proposed fields, optional matched SKU/version, trust tier, risk reasons, submission timestamp. Unique `(draft_id, revision)`. Submissions freeze the reviewed payload and evidence; corrections create a new revision. |
| `lookup_results` | `id`, `revision_id`, provider and adapter version, normalized barcode, provider record reference, lookup outcome, allowed normalized fields and retrieval timestamp. Record hits, misses, conflicts and provider failures separately. Persist and cache provider data within its terms. |
| `ingestion_evidence` | `id`, `revision_id`, client evidence UUID, capture purpose, private object reference, checksum, uploader, captured/uploaded timestamps and upload status. Store scope comes from the draft. Only validated, available objects may back a decision. Deduplicate evidence retries within the draft and preserve evidence linked to submitted revisions. |
| `field_suggestions` | `id`, `revision_id`, field path, proposed value, source reference, extraction/model version where applicable, confidence and timestamp. Keep provider and OCR proposals with their provenance. |
| `field_confirmations` | `id`, `revision_id`, field path, confirmed value or declaration state, confirmer, time, evidence reference and optional suggestion reference. One accepted confirmation per field per submitted revision. A person checks safety-critical fields against the actual label. |
| `product_authenticity_decisions` | `id`, `product_version_id`, review store context, verifier, decision, reason, checked facts, decision time and optional prior decision. Manager or Super Admin decides `VERIFY`, `HOLD` or `REJECT`. A recall or new risk can supersede a verification. |
| `lot_authenticity_decisions` | `id`, `lot_id`, decision, source (`HUMAN` or `SYSTEM`), verifier for human decisions, rule version for automated decisions, checked facts, reason, decision time and optional prior decision. Decisions include `PASS`, `HOLD` and `REJECT`. Retain the rule inputs and evidence used for the check. |
| `product_authenticity_evidence`, `lot_authenticity_evidence` | Decision-to-evidence links with a composite key per pair. Validate authorization and evidence scope when adding links or opening objects. Supplier and invoice references may appear in checked facts, with the receipt and supplier records owned by Inventory. |

Authorize an assigned Receiver to capture and submit intake data and the physical receipt. An assigned Manager or authorized Super Admin can review and edit drafts, decide product data approval and authenticity, and manage store go-live and price. A creator or material editor cannot approve their own product version. Product authenticity checks exclude the original product-data creator and the version creator if different, a proposed safeguard for later versions. A human lot verifier must differ from the receiving actor. Super Admin can act as an independent checker and has the same conflict rules. Ordinary receipts are Receiver-only.

## 4. From scan to store listing

1. **Resolve the scan.** Validate the barcode and check digit where supported. Query the approved internal catalogue first. On a miss, use configured provider adapters with rate limits, source attribution and retention policies. A lookup outcome cannot grant approval or verification.
2. **Capture and submit.** Save guided photos of the front, back, ingredients, nutrition, allergen statement, dates and MRP as applicable, with human confirmations. An unchanged known item is Tier 1. A corroborated external match consistent with product identity, net quantity and MRP on the label is Tier 2 and still needs data approval, product verification and a first-lot check. A conflicting, unreliable or low-confidence match is Tier 3 and goes to review. A miss with unreadable or incomplete label evidence is Tier 4 and requires manual entry plus photos before review. A known barcode with changed packaging or formulation follows new-version review.
3. **Receive physical stock.** Inventory validates role, store, lot facts, supplier and idempotency. It posts receipt, lots, movements and counters in one transaction. A received lot may reference a reviewable SKU and unapproved versions, with the physical units in the blocked bucket until eligible. Offline scans and draft sync create intake records. Each receipt requires separate online validation. A normal-risk Tier 1 lot can pass automatically only with an accepted supplier, matching MRP and approved label version, acceptable shelf life and no fired risk rule. Record the ruleset and input facts for Manager sample audits.
4. **Record independent decisions.** Catalogue records approval for the exact immutable product version. Authenticity records product verification and the lot check as distinct decisions with separate audit events. An authorized reviewer can request more evidence, hold or reject. Record contributors, actors, evidence, reasons, timestamps, store context and request IDs so the decision can be reconstructed.
5. **Evaluate publication.** For the serving store, require enabled go-live, complete approved content including the required image and tax classification, effective product verification, and a valid price within MRP. Require at least one lot that has passed its lot check, is outside quarantine, matches the pinned label and applicable MRP, passes shelf-life policy and has unreserved sellable quantity. Inventory can establish that eligibility before go-live so the Manager can enable the listing. The customer and call desk see the pinned approved label before adding to cart. Checkout revalidates price and eligibility against authoritative records.
6. **Handle a changed label.** Keep new-label lots blocked while old-label lots remain sellable under the same store listing. Allow a Manager-approved cutover after old stock clears or route new stock to a separately identified variant. With a shared barcode, require explicit authorized resolution before a second variant can be used for receiving. Automatic barcode matching must remain unambiguous. Never substitute a new label for stock carrying the old one.

## 5. Transaction and integrity rules

| Change | Required behavior |
|---|---|
| Draft sync or submission retry | Return the original result for the same authorized idempotency key and payload. Reject key reuse with divergent content and conflicting expected revisions. Deduplicate creation of draft revisions and reviewable product versions. |
| Concurrent barcode claims or reviews | A single active mapping wins a barcode claim. Lock the reviewed subject when validating eligibility and changing its effective decision. Require the client's expected version or prior decision so a stale approval cannot replace a newer hold or review. |
| Store go-live or price update | Validate store scope, exact version, approval, effective verification, price and stock gates on enable. Serialize version and price changes per listing and retain each change in history. A failed gate leaves the prior committed state intact. |
| Lot hold, rejection or release | Authenticity and Inventory coordinate in the same transaction. Inventory owns reservation reallocation or shortfall handling, movements and balances. Release calls Inventory to recheck all current eligibility conditions. A product hold removes publication eligibility for that version and triggers affected stock handling through Inventory. |
| Cache and expiration | Invalidate affected store/SKU views after commit on effective decisions, content, prices, go-live or stock changes. Recompute on shelf-life boundary and bound cache validity by the next time-based eligibility change. Use authoritative state at checkout and fail closed when a required fact is missing. |
| Record retention | Restrict deletion of versions, evidence and decision history referenced by reviews, receipts, lots or commerce. Preserve order snapshots through later product, price or label changes. Define evidence retention and disposal before the pilot, including provider-specific retention limits. |

## 6. Design acceptance scenarios

| Scenario | Expected result |
|---|---|
| Valid known barcode and unchanged label | Intake finds the approved SKU/version first. An accepted supplier, matching MRP and label, sufficient shelf life and no risk flag allow a recorded system lot pass. Failure of any input routes the lot to review. |
| Unknown barcode, provider disagreement or incomplete label | Evidence and provider provenance survive manual fallback. OCR suggestions cannot satisfy approval. Uncaptured ingredients, nutrition or allergen data block packaged-food publication. |
| Creator, editor or receiver attempts to check their own work | Reject creator/editor data self-approval, creator product self-verification and receiver lot self-verification, including for privileged actors. A different authorized checker can finish the review. |
| Unauthorized store access or receipt post | An unassigned Manager cannot review a store's drafts or evidence. Manager and Super Admin cannot post an ordinary receipt. |
| Independent gates and cross-store listings | Data approval alone cannot verify authenticity or publish. Go-live in one store has no effect on another store. Missing price, above-MRP price, expired stock, quarantined stock and zero unreserved quantity all block publication. |
| Label changes and same-barcode variants | Both label versions remain traceable. The new lot stays blocked pending approved resolution. Published label data matches the version allocated at checkout, and duplicate active barcode ownership is rejected. |
| Replay, stale edits and decision races | Replayed upload and submission create one record set. An incompatible payload or stale version reports a conflict. A concurrent hold and enable cannot leave an ineligible listing visible in authoritative reads. |
| Hold with active reservations | Inventory reallocates or records the exact shortfall under the same transaction, with unchanged physical custody totals and no additional sale from affected stock. |

## 7. Open decisions and next design slice

- Review the proposed product/SKU split, GTIN normalization, use of a single pinned version per store/SKU, shared-barcode variant routing, and version-creator verification safeguard during receiving design.
- Confirm category-specific declaration rules, supplier acceptance ownership and criteria, risk rules and shelf-life thresholds, authorized review scope for global versions, and evidence retention. Use restricted store-scoped review until cross-store authorization is defined.
- Design the Inventory and Reservations ERD next. Define supplier acceptance references, receiving idempotency, lot identity including pack MRP and label version, eligibility across version changes, atomic hold/release, and reservation allocation against the listing version.
- Finalize the physical schema, indexes, enum representations, decision pointers and API contracts after those dependencies are agreed.

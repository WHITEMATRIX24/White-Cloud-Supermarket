# Implemented domain relationships

These Mermaid diagrams use the migrated PostgreSQL foreign keys at revision `0023_customer_profile_details`. Each diagram shows relationships inside one group. Cross-group references follow the diagrams. The master view selects the main operational paths.

## Identity, platform and audit

```mermaid
erDiagram
    AUDIT_EVENTS {
        uuid id PK
    }
    AUTH_SESSIONS {
        uuid id PK
    }
    CUSTOMER_ADDRESSES {
        uuid id PK
    }
    CUSTOMER_OTP_CHALLENGES {
        uuid id PK
    }
    CUSTOMER_PROFILES {
        uuid user_id PK
    }
    LEGAL_ENTITIES {
        uuid id PK
    }
    MFA_CREDENTIALS {
        uuid staff_id PK
    }
    PERMISSIONS {
        key code PK
    }
    REFRESH_TOKENS {
        key token_hash PK
    }
    ROLE_PERMISSIONS {
        key role_code PK
        key permission_code PK
    }
    ROLES {
        key code PK
    }
    SERVICE_AREA_POSTAL_CODES {
        uuid service_area_id PK
        key postal_code PK
    }
    SERVICE_AREAS {
        uuid id PK
    }
    STAFF_CREDENTIALS {
        uuid staff_id PK
    }
    STAFF_PROFILES {
        uuid user_id PK
    }
    STORE_CLOSURES {
        uuid id PK
    }
    STORE_OPERATING_HOURS {
        uuid schedule_id PK
        key weekday PK
        key opens_minute PK
    }
    STORE_SCHEDULES {
        uuid id PK
    }
    STORE_SERVICE_AREAS {
        uuid store_id PK
        uuid service_area_id PK
    }
    STORES {
        uuid id PK
    }
    USER_ROLES {
        uuid id PK
    }
    USERS {
        uuid id PK
    }
    USERS o|--o{ AUDIT_EVENTS : "actor_user_id"
    STORES o|--o{ AUDIT_EVENTS : "store_id"
    USERS ||--o{ AUTH_SESSIONS : "user_id"
    CUSTOMER_PROFILES ||--o{ CUSTOMER_ADDRESSES : "customer_id"
    USERS ||--o{ CUSTOMER_PROFILES : "user_id_account_type"
    STAFF_PROFILES ||--o| MFA_CREDENTIALS : "staff_id"
    AUTH_SESSIONS ||--o{ REFRESH_TOKENS : "session_id"
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : "permission_code"
    ROLES ||--o{ ROLE_PERMISSIONS : "role_code"
    SERVICE_AREAS ||--o{ SERVICE_AREA_POSTAL_CODES : "service_area_id"
    STAFF_PROFILES ||--o| STAFF_CREDENTIALS : "staff_id"
    USERS ||--o{ STAFF_PROFILES : "user_id_account_type"
    USERS ||--o{ STORE_CLOSURES : "actor_id"
    USERS o|--o{ STORE_CLOSURES : "cancelled_by"
    STORES ||--o{ STORE_CLOSURES : "store_id"
    STORE_SCHEDULES ||--o{ STORE_OPERATING_HOURS : "schedule_id"
    USERS ||--o{ STORE_SCHEDULES : "actor_id"
    STORES ||--o{ STORE_SCHEDULES : "store_id"
    SERVICE_AREAS ||--o{ STORE_SERVICE_AREAS : "service_area_id"
    STORES ||--o{ STORE_SERVICE_AREAS : "store_id"
    LEGAL_ENTITIES ||--o{ STORES : "legal_entity_id"
    USERS o|--o{ USER_ROLES : "granted_by_id"
    USERS o|--o{ USER_ROLES : "revoked_by_id"
    ROLES ||--o{ USER_ROLES : "role_code"
    STORES o|--o{ USER_ROLES : "store_id"
    USERS ||--o{ USER_ROLES : "user_id_account_type"
```

## Catalogue, ingestion, authenticity and tax

```mermaid
erDiagram
    CATEGORIES {
        uuid id PK
    }
    CATEGORY_PUBLICATION_POLICIES {
        uuid category_id PK
    }
    DELIVERY_TAX_PROFILES {
        uuid id PK
    }
    EVIDENCE_BUNDLE_ITEMS {
        uuid bundle_id PK
        uuid evidence_id PK
    }
    EVIDENCE_BUNDLES {
        uuid id PK
    }
    EVIDENCE_OBJECTS {
        uuid id PK
    }
    INGESTION_BARCODE_LOOKUPS {
        uuid id PK
    }
    INGESTION_CONFIRMATIONS {
        uuid id PK
    }
    INGESTION_DRAFT_EVIDENCE {
        uuid draft_id PK
        uuid evidence_id PK
    }
    INGESTION_DRAFTS {
        uuid id PK
    }
    INGESTION_EXTRACTION_RUNS {
        uuid id PK
    }
    INGESTION_OBSERVATIONS {
        uuid id PK
    }
    INGESTION_PROVIDER_CACHE {
        key key PK
    }
    INGESTION_SUPPLIER_CATALOGUE {
        uuid id PK
    }
    LOT_AUTHENTICITY_DECISIONS {
        uuid id PK
    }
    PRODUCT_AUTHENTICITY_DECISIONS {
        uuid id PK
    }
    PRODUCT_DATA_DECISIONS {
        uuid id PK
    }
    PRODUCT_LABEL_VERSIONS {
        uuid id PK
    }
    PRODUCT_MEDIA {
        uuid id PK
    }
    PRODUCT_TAX_PROFILES {
        uuid id PK
    }
    PRODUCT_VERSION_CONTRIBUTORS {
        uuid product_version_id PK
        uuid user_id PK
    }
    PRODUCT_VERSION_ORIGINS {
        uuid product_version_id PK
    }
    PRODUCT_VERSIONS {
        uuid id PK
    }
    PRODUCTS {
        uuid id PK
    }
    PUBLICATION_COMMANDS {
        uuid actor_user_id PK
        uuid request_id PK
    }
    SKU_BARCODES {
        uuid id PK
    }
    SKUS {
        uuid id PK
    }
    STORE_LISTINGS {
        uuid id PK
    }
    STORE_PRICE_VERSIONS {
        uuid id PK
    }
    STORE_TAX_CONTEXTS {
        uuid id PK
    }
    SUPPLIERS {
        uuid id PK
    }
    TAX_CLASSIFICATIONS {
        uuid id PK
    }
    CATEGORIES o|--o{ CATEGORIES : "parent_id"
    CATEGORIES ||--o| CATEGORY_PUBLICATION_POLICIES : "category_id"
    TAX_CLASSIFICATIONS ||--o{ DELIVERY_TAX_PROFILES : "classification_id"
    EVIDENCE_BUNDLES ||--o{ EVIDENCE_BUNDLE_ITEMS : "bundle_id_store_id"
    EVIDENCE_OBJECTS ||--o{ EVIDENCE_BUNDLE_ITEMS : "evidence_id_store_id"
    INGESTION_DRAFT_EVIDENCE ||--o{ INGESTION_CONFIRMATIONS : "draft_id_evidence_id"
    INGESTION_OBSERVATIONS ||--o{ INGESTION_CONFIRMATIONS : "observation_id_draft_id_field"
    INGESTION_DRAFTS ||--o{ INGESTION_DRAFT_EVIDENCE : "draft_id_store_id"
    EVIDENCE_OBJECTS ||--o{ INGESTION_DRAFT_EVIDENCE : "evidence_id_store_id"
    SKUS o|--o{ INGESTION_DRAFTS : "candidate_sku_id"
    PRODUCT_VERSIONS o|--o{ INGESTION_DRAFTS : "candidate_version_id_candidate_sku_id"
    INGESTION_BARCODE_LOOKUPS o|--o{ INGESTION_DRAFTS : "lookup_id_store_id"
    PRODUCT_VERSIONS o|--o{ INGESTION_DRAFTS : "submitted_version_id_submitted_sku_id"
    SUPPLIERS o|--o{ INGESTION_DRAFTS : "supplier_id"
    INGESTION_DRAFT_EVIDENCE ||--o{ INGESTION_EXTRACTION_RUNS : "draft_id_evidence_id"
    INGESTION_DRAFT_EVIDENCE o|--o{ INGESTION_OBSERVATIONS : "draft_id_evidence_id"
    INGESTION_DRAFTS ||--o{ INGESTION_OBSERVATIONS : "draft_id_store_id"
    INGESTION_EXTRACTION_RUNS o|--o{ INGESTION_OBSERVATIONS : "extraction_id_draft_id_evidence_id"
    SUPPLIERS ||--o{ INGESTION_SUPPLIER_CATALOGUE : "supplier_id"
    EVIDENCE_BUNDLES ||--o{ LOT_AUTHENTICITY_DECISIONS : "evidence_bundle_id_store_id"
    LOT_AUTHENTICITY_DECISIONS o|--o{ LOT_AUTHENTICITY_DECISIONS : "previous_id_lot_id"
    PRODUCT_VERSIONS ||--o{ LOT_AUTHENTICITY_DECISIONS : "product_version_id"
    PRODUCT_AUTHENTICITY_DECISIONS o|--o{ PRODUCT_AUTHENTICITY_DECISIONS : "previous_id_product_version_id_store_id"
    EVIDENCE_BUNDLES ||--o{ PRODUCT_AUTHENTICITY_DECISIONS : "evidence_bundle_id_store_id"
    PRODUCT_VERSIONS ||--o{ PRODUCT_AUTHENTICITY_DECISIONS : "product_version_id"
    EVIDENCE_BUNDLES ||--o{ PRODUCT_DATA_DECISIONS : "evidence_bundle_id_store_id"
    PRODUCT_DATA_DECISIONS o|--o{ PRODUCT_DATA_DECISIONS : "previous_id_product_version_id_store_id"
    PRODUCT_VERSIONS ||--o{ PRODUCT_DATA_DECISIONS : "product_version_id"
    SKUS ||--o{ PRODUCT_LABEL_VERSIONS : "sku_id"
    PRODUCT_VERSIONS ||--o{ PRODUCT_MEDIA : "version_id"
    TAX_CLASSIFICATIONS ||--o{ PRODUCT_TAX_PROFILES : "classification_id"
    PRODUCT_VERSIONS ||--o{ PRODUCT_VERSION_CONTRIBUTORS : "product_version_id"
    PRODUCT_VERSIONS o|--o{ PRODUCT_VERSION_ORIGINS : "predecessor_id_sku_id"
    PRODUCT_VERSIONS ||--o{ PRODUCT_VERSION_ORIGINS : "product_version_id_sku_id"
    CATEGORIES o|--o{ PRODUCT_VERSIONS : "category_id"
    PRODUCT_LABEL_VERSIONS ||--o{ PRODUCT_VERSIONS : "label_version_id_sku_id"
    SKUS ||--o{ PRODUCT_VERSIONS : "sku_id"
    TAX_CLASSIFICATIONS o|--o{ PRODUCT_VERSIONS : "tax_classification_id"
    SKUS ||--o{ SKU_BARCODES : "sku_id"
    PRODUCTS ||--o{ SKUS : "product_id"
    PRODUCT_VERSIONS ||--o{ STORE_LISTINGS : "product_version_id_sku_id"
    SKUS ||--o{ STORE_LISTINGS : "sku_id"
    STORE_LISTINGS ||--o{ STORE_PRICE_VERSIONS : "listing_id_sku_id"
    PRODUCT_VERSIONS ||--o{ STORE_PRICE_VERSIONS : "product_version_id_sku_id"
```

## Inventory and planning

```mermaid
erDiagram
    BINS {
        uuid id PK
    }
    BLOCKED_CUSTODY {
        uuid lot_id PK
        uuid bin_id PK
        key cause PK
    }
    CAPACITY_ALLOCATIONS {
        uuid id PK
    }
    CAPACITY_POLICIES {
        uuid id PK
    }
    CAPACITY_WINDOWS {
        uuid id PK
    }
    DELIVERY_FEE_RULES {
        uuid id PK
    }
    INVENTORY_DAMAGE_OBSERVATIONS {
        uuid id PK
    }
    INVENTORY_EXCEPTIONS {
        uuid id PK
    }
    INVENTORY_RECONCILIATION_RUNS {
        uuid id PK
    }
    INVENTORY_REQUESTS {
        uuid id PK
    }
    LOT_BIN_BALANCES {
        uuid lot_id PK
        uuid bin_id PK
    }
    LOTS {
        uuid id PK
    }
    RESERVATION_ALLOCATIONS {
        uuid id PK
    }
    RESERVATION_LINES {
        uuid id PK
    }
    RESERVATIONS {
        uuid id PK
    }
    STOCK_COUNT_LINES {
        uuid id PK
    }
    STOCK_COUNT_SESSIONS {
        uuid id PK
    }
    STOCK_MOVEMENT_DETAILS {
        uuid movement_id PK
    }
    STOCK_MOVEMENTS {
        uuid id PK
    }
    STOCK_RECEIPTS {
        uuid id PK
    }
    STORE_INVENTORY {
        uuid store_id PK
        uuid sku_id PK
    }
    LOT_BIN_BALANCES ||--o{ BLOCKED_CUSTODY : "lot_id_bin_id"
    CAPACITY_WINDOWS ||--o{ CAPACITY_ALLOCATIONS : "window_id_store_id"
    CAPACITY_POLICIES ||--o{ CAPACITY_WINDOWS : "policy_id_store_id_max_orders_max_item_units"
    LOT_BIN_BALANCES ||--o{ INVENTORY_DAMAGE_OBSERVATIONS : "lot_id_bin_id_store_id"
    LOTS o|--o{ INVENTORY_EXCEPTIONS : "lot_id_store_id"
    STOCK_COUNT_LINES o|--o{ INVENTORY_REQUESTS : "count_line_id_store_id_lot_id_bin_id"
    LOT_BIN_BALANCES ||--o{ INVENTORY_REQUESTS : "lot_id_bin_id_store_id"
    BINS ||--o{ LOT_BIN_BALANCES : "bin_id_store_id"
    LOTS ||--o{ LOT_BIN_BALANCES : "lot_id_store_id"
    BINS ||--o{ LOTS : "bin_id_store_id"
    STOCK_RECEIPTS ||--o{ LOTS : "stock_receipt_id_store_id"
    STORE_INVENTORY ||--o{ LOTS : "store_id_sku_id"
    RESERVATION_LINES ||--o{ RESERVATION_ALLOCATIONS : "line_id_store_id_sku_id_product_version_id"
    LOT_BIN_BALANCES ||--o{ RESERVATION_ALLOCATIONS : "lot_id_bin_id_store_id"
    LOTS ||--o{ RESERVATION_ALLOCATIONS : "lot_id_store_id_sku_id_product_version_id"
    STOCK_MOVEMENTS ||--o{ RESERVATION_ALLOCATIONS : "movement_id"
    RESERVATIONS ||--o{ RESERVATION_LINES : "reservation_id_order_id_store_id"
    LOT_BIN_BALANCES ||--o{ STOCK_COUNT_LINES : "lot_id_bin_id_store_id"
    STOCK_COUNT_SESSIONS ||--o{ STOCK_COUNT_LINES : "session_id_store_id"
    STOCK_COUNT_SESSIONS o|--o{ STOCK_COUNT_SESSIONS : "recount_of_id_store_id"
    STOCK_MOVEMENTS ||--o| STOCK_MOVEMENT_DETAILS : "movement_id"
    LOTS ||--o{ STOCK_MOVEMENTS : "lot_id"
```

## Commerce and payments

```mermaid
erDiagram
    ASSISTED_ORDER_SESSIONS {
        uuid id PK
    }
    ASSISTED_PAYMENT_MESSAGES {
        uuid order_id PK
    }
    CART_ITEMS {
        uuid cart_id PK
        uuid sku_id PK
    }
    CARTS {
        uuid id PK
    }
    CHECKOUT_QUOTES {
        uuid id PK
    }
    ORDER_DOOR_COLLECTIONS {
        uuid order_id PK
    }
    ORDER_EXCEPTIONS {
        uuid id PK
    }
    ORDER_ITEMS {
        uuid id PK
    }
    ORDER_STATE_HISTORY {
        uuid id PK
    }
    ORDERS {
        uuid id PK
    }
    PAYMENT_ATTEMPTS {
        uuid id PK
    }
    PAYMENT_CAPTURES {
        uuid id PK
    }
    PAYMENT_EVENTS {
        uuid id PK
    }
    PAYMENT_RECONCILIATION_RUNS {
        uuid id PK
    }
    PAYMENT_REFUND_ATTEMPTS {
        uuid refund_id PK
    }
    PAYMENT_REFUND_ITEM_ALLOCATIONS {
        uuid refund_id PK
        uuid order_item_id PK
    }
    PAYMENT_REFUND_REQUESTS {
        uuid id PK
    }
    CARTS o|--o{ ASSISTED_ORDER_SESSIONS : "cart_id_customer_id"
    ORDERS o|--o{ ASSISTED_ORDER_SESSIONS : "order_id_store_id"
    CHECKOUT_QUOTES o|--o{ ASSISTED_ORDER_SESSIONS : "quote_id"
    PAYMENT_ATTEMPTS o|--o{ ASSISTED_PAYMENT_MESSAGES : "attempt_id"
    ORDERS ||--o| ASSISTED_PAYMENT_MESSAGES : "order_id"
    ASSISTED_ORDER_SESSIONS ||--o| ASSISTED_PAYMENT_MESSAGES : "session_id"
    CARTS ||--o{ CART_ITEMS : "cart_id"
    CARTS ||--o{ CHECKOUT_QUOTES : "cart_id_customer_id"
    ORDERS ||--o| ORDER_DOOR_COLLECTIONS : "order_id"
    ORDERS ||--o{ ORDER_EXCEPTIONS : "order_id_store_id"
    ORDERS ||--o{ ORDER_ITEMS : "order_id_store_id"
    ORDERS ||--o{ ORDER_STATE_HISTORY : "order_id"
    CHECKOUT_QUOTES ||--o{ ORDERS : "quote_id_customer_id_store_id_service_area_id"
    ORDERS ||--o{ PAYMENT_ATTEMPTS : "order_id"
    PAYMENT_ATTEMPTS ||--o{ PAYMENT_CAPTURES : "attempt_id_provider_order_id"
    PAYMENT_ATTEMPTS o|--o{ PAYMENT_EVENTS : "attempt_id"
    PAYMENT_CAPTURES o|--o{ PAYMENT_EVENTS : "capture_id"
    PAYMENT_ATTEMPTS ||--o{ PAYMENT_RECONCILIATION_RUNS : "payment_attempt_id"
    PAYMENT_REFUND_REQUESTS ||--o| PAYMENT_REFUND_ATTEMPTS : "refund_id"
    ORDER_ITEMS ||--o{ PAYMENT_REFUND_ITEM_ALLOCATIONS : "order_item_id"
    PAYMENT_REFUND_REQUESTS ||--o{ PAYMENT_REFUND_ITEM_ALLOCATIONS : "refund_id"
    PAYMENT_CAPTURES ||--o{ PAYMENT_REFUND_REQUESTS : "capture_id"
```

## Fulfilment, delivery and accounting

```mermaid
erDiagram
    DELIVERY_ATTEMPTS {
        uuid id PK
    }
    DELIVERY_DOOR_PAYMENTS {
        uuid order_id PK
    }
    DELIVERY_OTP_CHALLENGES {
        uuid id PK
    }
    DELIVERY_PROOFS {
        uuid attempt_id PK
    }
    DELIVERY_RETURN_DISPOSITIONS {
        uuid receipt_id PK
        uuid pick_scan_id PK
    }
    DELIVERY_RETURN_RECEIPT_ITEMS {
        uuid receipt_id PK
        uuid pick_scan_id PK
    }
    DELIVERY_RETURN_RECEIPTS {
        uuid id PK
    }
    DELIVERY_TASKS {
        uuid id PK
    }
    DELIVERY_UPI_SESSIONS {
        uuid id PK
    }
    DISPATCH_BAG_SCANS {
        uuid attempt_id PK
        uuid bag_id PK
    }
    DISPATCH_LINES {
        uuid pick_scan_id PK
    }
    INVOICE_CREDIT_LINES {
        uuid credit_id PK
        uuid invoice_line_id PK
    }
    INVOICE_CREDIT_NOTES {
        uuid id PK
    }
    INVOICE_DOCUMENT_POLICIES {
        uuid id PK
    }
    INVOICE_DOCUMENT_SEQUENCES {
        uuid entity_id PK
        key series PK
        key fiscal_year PK
    }
    INVOICE_LINES {
        uuid id PK
    }
    INVOICES {
        uuid id PK
    }
    ORDER_BAG_EVENTS {
        uuid id PK
    }
    ORDER_BAG_ITEMS {
        uuid bag_id PK
        uuid pick_scan_id PK
    }
    ORDER_BAGS {
        uuid id PK
    }
    ORDER_FULFILMENT_ADJUSTMENTS {
        uuid id PK
    }
    PICK_SCANS {
        uuid id PK
    }
    PICK_TASK_ITEMS {
        uuid id PK
    }
    PICK_TASKS {
        uuid id PK
    }
    RIDER_ASSIGNMENT_EVENTS {
        uuid id PK
    }
    RIDER_CASH_SETTLEMENT_ITEMS {
        uuid order_id PK
    }
    RIDER_CASH_SETTLEMENTS {
        uuid id PK
    }
    SHORT_PICK_REPORTS {
        uuid id PK
    }
    UNPICK_TASKS {
        uuid id PK
    }
    DELIVERY_TASKS ||--o{ DELIVERY_ATTEMPTS : "task_id"
    DELIVERY_ATTEMPTS ||--o{ DELIVERY_DOOR_PAYMENTS : "attempt_id"
    DELIVERY_ATTEMPTS ||--o{ DELIVERY_OTP_CHALLENGES : "attempt_id"
    DELIVERY_ATTEMPTS ||--o| DELIVERY_PROOFS : "attempt_id"
    DELIVERY_OTP_CHALLENGES ||--o| DELIVERY_PROOFS : "challenge_id"
    DELIVERY_RETURN_RECEIPT_ITEMS ||--o| DELIVERY_RETURN_DISPOSITIONS : "receipt_id_pick_scan_id"
    DISPATCH_LINES ||--o{ DELIVERY_RETURN_RECEIPT_ITEMS : "pick_scan_id"
    DELIVERY_RETURN_RECEIPTS ||--o{ DELIVERY_RETURN_RECEIPT_ITEMS : "receipt_id"
    ORDER_BAGS ||--o| DELIVERY_RETURN_RECEIPTS : "bag_id"
    DELIVERY_TASKS ||--o{ DELIVERY_RETURN_RECEIPTS : "task_id"
    DELIVERY_ATTEMPTS ||--o{ DELIVERY_UPI_SESSIONS : "attempt_id"
    DELIVERY_ATTEMPTS ||--o{ DISPATCH_BAG_SCANS : "attempt_id"
    ORDER_BAGS ||--o{ DISPATCH_BAG_SCANS : "bag_id"
    DELIVERY_ATTEMPTS ||--o{ DISPATCH_LINES : "attempt_id"
    PICK_SCANS ||--o| DISPATCH_LINES : "pick_scan_id"
    INVOICE_CREDIT_NOTES ||--o{ INVOICE_CREDIT_LINES : "credit_id"
    INVOICE_LINES ||--o{ INVOICE_CREDIT_LINES : "invoice_line_id"
    INVOICES ||--o{ INVOICE_CREDIT_NOTES : "invoice_id"
    INVOICES ||--o{ INVOICE_LINES : "invoice_id"
    INVOICE_DOCUMENT_POLICIES ||--o{ INVOICES : "policy_id"
    ORDER_BAGS ||--o{ ORDER_BAG_EVENTS : "bag_id"
    ORDER_BAGS ||--o{ ORDER_BAG_ITEMS : "bag_id"
    PICK_SCANS ||--o{ ORDER_BAG_ITEMS : "pick_scan_id"
    PICK_TASKS ||--o{ ORDER_BAGS : "task_id"
    PICK_TASKS ||--o{ PICK_SCANS : "task_id"
    PICK_TASK_ITEMS ||--o{ PICK_SCANS : "task_item_id"
    PICK_TASKS ||--o{ PICK_TASK_ITEMS : "task_id"
    DELIVERY_TASKS ||--o{ RIDER_ASSIGNMENT_EVENTS : "task_id"
    DELIVERY_DOOR_PAYMENTS ||--o| RIDER_CASH_SETTLEMENT_ITEMS : "order_id"
    RIDER_CASH_SETTLEMENTS ||--o{ RIDER_CASH_SETTLEMENT_ITEMS : "settlement_id"
    PICK_TASKS ||--o{ SHORT_PICK_REPORTS : "task_id"
    PICK_TASKS ||--o{ UNPICK_TASKS : "pick_task_id"
    PICK_SCANS ||--o| UNPICK_TASKS : "scan_id"
```

## Support and notifications

```mermaid
erDiagram
    NOTIFICATION_ATTEMPTS {
        uuid id PK
    }
    NOTIFICATION_PREFERENCES {
        uuid customer_id PK
        key channel PK
    }
    NOTIFICATION_RECORDS {
        uuid id PK
    }
    NOTIFICATION_TEMPLATES {
        uuid id PK
    }
    OUTBOX_EVENTS {
        uuid id PK
    }
    SUPPORT_CASE_DECISIONS {
        uuid id PK
    }
    SUPPORT_CASE_EVENTS {
        uuid id PK
    }
    SUPPORT_CASE_MESSAGES {
        uuid id PK
    }
    SUPPORT_CASES {
        uuid id PK
    }
    SUPPORT_OFFLINE_REFUNDS {
        uuid id PK
    }
    NOTIFICATION_RECORDS ||--o{ NOTIFICATION_ATTEMPTS : "notification_id"
    OUTBOX_EVENTS ||--o{ NOTIFICATION_RECORDS : "event_id"
    NOTIFICATION_TEMPLATES ||--o{ NOTIFICATION_RECORDS : "template_id"
    SUPPORT_CASES ||--o{ SUPPORT_CASE_DECISIONS : "case_id"
    SUPPORT_CASES ||--o{ SUPPORT_CASE_EVENTS : "case_id"
    SUPPORT_CASES ||--o{ SUPPORT_CASE_MESSAGES : "case_id"
    SUPPORT_CASES ||--o{ SUPPORT_OFFLINE_REFUNDS : "case_id"
```

## Cross-group references

- `assisted_order_sessions (agent_id)` references `users (id)`.
- `assisted_order_sessions (customer_id)` references `customer_profiles (user_id)`.
- `assisted_order_sessions (store_id)` references `stores (id)`.
- `bins (store_id)` references `stores (id)`.
- `capacity_allocations (order_id, store_id)` references `orders (id, store_id)`.
- `capacity_policies (actor_id)` references `users (id)`.
- `capacity_policies (store_id)` references `stores (id)`.
- `cart_items (sku_id)` references `skus (id)`.
- `carts (address_id, customer_id)` references `customer_addresses (id, customer_id)`.
- `carts (customer_id)` references `customer_profiles (user_id)`.
- `carts (store_id)` references `stores (id)`.
- `checkout_quotes (address_id, customer_id)` references `customer_addresses (id, customer_id)`.
- `checkout_quotes (capacity_policy_id)` references `capacity_policies (id)`.
- `checkout_quotes (store_id, service_area_id)` references `store_service_areas (store_id, service_area_id)`.
- `delivery_attempts (rider_id)` references `users (id)`.
- `delivery_door_payments (order_id)` references `order_door_collections (order_id)`.
- `delivery_door_payments (rider_id)` references `users (id)`.
- `delivery_fee_rules (actor_id)` references `users (id)`.
- `delivery_fee_rules (store_id, service_area_id)` references `store_service_areas (store_id, service_area_id)`.
- `delivery_fee_rules (tax_profile_id)` references `delivery_tax_profiles (id)`.
- `delivery_proofs (order_id)` references `orders (id)`.
- `delivery_proofs (rider_id)` references `users (id)`.
- `delivery_return_dispositions (actor_id)` references `users (id)`.
- `delivery_return_dispositions (moved_id)` references `stock_movements (id)`.
- `delivery_return_receipt_items (movement_id)` references `stock_movements (id)`.
- `delivery_return_receipts (bin_id)` references `bins (id)`.
- `delivery_return_receipts (received_by)` references `users (id)`.
- `delivery_tasks (order_id, store_id)` references `orders (id, store_id)`.
- `delivery_tasks (rider_id)` references `users (id)`.
- `delivery_tax_profiles (actor_id)` references `users (id)`.
- `delivery_upi_sessions (order_id)` references `order_door_collections (order_id)`.
- `dispatch_lines (movement_id)` references `stock_movements (id)`.
- `evidence_bundles (store_id)` references `stores (id)`.
- `evidence_objects (store_id)` references `stores (id)`.
- `evidence_objects (uploaded_by)` references `users (id)`.
- `ingestion_barcode_lookups (actor_id)` references `users (id)`.
- `ingestion_barcode_lookups (store_id)` references `stores (id)`.
- `ingestion_confirmations (actor_id)` references `users (id)`.
- `ingestion_draft_evidence (actor_id)` references `users (id)`.
- `ingestion_drafts (created_by)` references `users (id)`.
- `ingestion_drafts (store_id)` references `stores (id)`.
- `ingestion_extraction_runs (actor_id)` references `users (id)`.
- `ingestion_observations (actor_id)` references `users (id)`.
- `ingestion_supplier_catalogue (store_id)` references `stores (id)`.
- `inventory_damage_observations (actor_id)` references `users (id)`.
- `inventory_damage_observations (evidence_id, store_id)` references `evidence_objects (id, store_id)`.
- `inventory_exceptions (acknowledged_by)` references `users (id)`.
- `inventory_exceptions (sku_id)` references `skus (id)`.
- `inventory_exceptions (store_id)` references `stores (id)`.
- `inventory_reconciliation_runs (actor_id)` references `users (id)`.
- `inventory_reconciliation_runs (store_id)` references `stores (id)`.
- `inventory_requests (evidence_id, store_id)` references `evidence_objects (id, store_id)`.
- `inventory_requests (maker_id)` references `users (id)`.
- `inventory_requests (reviewer_id)` references `users (id)`.
- `invoice_credit_notes (entity_id)` references `legal_entities (id)`.
- `invoice_credit_notes (issued_by)` references `users (id)`.
- `invoice_credit_notes (offline_refund_id)` references `support_offline_refunds (id)`.
- `invoice_credit_notes (refund_id)` references `payment_refund_requests (id)`.
- `invoice_document_policies (approved_by)` references `users (id)`.
- `invoice_document_policies (store_id)` references `stores (id)`.
- `invoice_document_sequences (entity_id)` references `legal_entities (id)`.
- `invoice_lines (order_item_id)` references `order_items (id)`.
- `invoices (entity_id)` references `legal_entities (id)`.
- `invoices (issued_by)` references `users (id)`.
- `invoices (order_id)` references `orders (id)`.
- `invoices (store_id)` references `stores (id)`.
- `lot_authenticity_decisions (actor_user_id)` references `users (id)`.
- `lot_authenticity_decisions (lot_id, store_id, product_version_id)` references `lots (id, store_id, product_version_id)`.
- `lot_authenticity_decisions (store_id)` references `stores (id)`.
- `lots (label_version_id, sku_id)` references `product_label_versions (id, sku_id)`.
- `lots (product_version_id, sku_id)` references `product_versions (id, sku_id)`.
- `notification_preferences (customer_id)` references `customer_profiles (user_id)`.
- `notification_templates (approved_by)` references `users (id)`.
- `order_bag_events (actor_id)` references `users (id)`.
- `order_door_collections (authorized_by)` references `users (id)`.
- `order_fulfilment_adjustments (actor_id)` references `users (id)`.
- `order_fulfilment_adjustments (order_id)` references `orders (id)`.
- `order_fulfilment_adjustments (order_item_id)` references `order_items (id)`.
- `order_items (label_version_id, sku_id)` references `product_label_versions (id, sku_id)`.
- `order_items (price_version_id)` references `store_price_versions (id)`.
- `order_items (product_version_id, sku_id)` references `product_versions (id, sku_id)`.
- `order_state_history (actor_id)` references `users (id)`.
- `outbox_events (customer_id)` references `customer_profiles (user_id)`.
- `outbox_events (store_id)` references `stores (id)`.
- `pick_scans (allocation_id)` references `reservation_allocations (id)`.
- `pick_scans (movement_id)` references `stock_movements (id)`.
- `pick_scans (picker_id)` references `users (id)`.
- `pick_task_items (order_item_id)` references `order_items (id)`.
- `pick_tasks (order_id, store_id)` references `orders (id, store_id)`.
- `pick_tasks (picker_id)` references `users (id)`.
- `product_authenticity_decisions (actor_user_id)` references `users (id)`.
- `product_authenticity_decisions (store_id)` references `stores (id)`.
- `product_data_decisions (actor_user_id)` references `users (id)`.
- `product_data_decisions (store_id)` references `stores (id)`.
- `product_label_versions (created_by)` references `users (id)`.
- `product_media (approved_by)` references `users (id)`.
- `product_media (store_id)` references `stores (id)`.
- `product_media (uploaded_by)` references `users (id)`.
- `product_tax_profiles (reviewed_by)` references `users (id)`.
- `product_version_contributors (user_id)` references `users (id)`.
- `product_version_origins (store_id)` references `stores (id)`.
- `product_versions (created_by)` references `users (id)`.
- `products (created_by)` references `users (id)`.
- `publication_commands (actor_user_id)` references `users (id)`.
- `reservation_lines (order_item_id, order_id, store_id, sku_id, product_version_id)` references `order_items (id, order_id, store_id, sku_id, product_version_id)`.
- `reservations (order_id, store_id)` references `orders (id, store_id)`.
- `rider_assignment_events (actor_id)` references `users (id)`.
- `rider_assignment_events (rider_id)` references `users (id)`.
- `rider_cash_settlements (received_by)` references `users (id)`.
- `rider_cash_settlements (reviewed_by)` references `users (id)`.
- `rider_cash_settlements (rider_id)` references `users (id)`.
- `rider_cash_settlements (store_id)` references `stores (id)`.
- `short_pick_reports (allocation_id)` references `reservation_allocations (id)`.
- `short_pick_reports (decided_by)` references `users (id)`.
- `short_pick_reports (reported_by)` references `users (id)`.
- `stock_count_lines (evidence_id, store_id)` references `evidence_objects (id, store_id)`.
- `stock_count_sessions (counter_id)` references `users (id)`.
- `stock_count_sessions (reviewer_id)` references `users (id)`.
- `stock_count_sessions (store_id)` references `stores (id)`.
- `stock_movement_details (approval_actor_id)` references `users (id)`.
- `stock_movements (actor_user_id)` references `users (id)`.
- `stock_receipts (received_by)` references `users (id)`.
- `stock_receipts (store_id)` references `stores (id)`.
- `stock_receipts (supplier_id)` references `suppliers (id)`.
- `store_inventory (sku_id)` references `skus (id)`.
- `store_inventory (store_id)` references `stores (id)`.
- `store_listings (store_id)` references `stores (id)`.
- `store_price_versions (actor_user_id)` references `users (id)`.
- `store_tax_contexts (reviewed_by)` references `users (id)`.
- `store_tax_contexts (store_id)` references `stores (id)`.
- `support_case_decisions (actor_id)` references `users (id)`.
- `support_case_decisions (refund_id)` references `payment_refund_requests (id)`.
- `support_case_events (actor_id)` references `users (id)`.
- `support_case_messages (author_id)` references `users (id)`.
- `support_cases (customer_id)` references `customer_profiles (user_id)`.
- `support_cases (handler_id)` references `users (id)`.
- `support_cases (order_id, store_id)` references `orders (id, store_id)`.
- `support_cases (order_item_id)` references `order_items (id)`.
- `support_offline_refunds (confirmed_by)` references `users (id)`.
- `support_offline_refunds (order_id)` references `orders (id)`.
- `support_offline_refunds (requested_by)` references `users (id)`.
- `unpick_tasks (finished_by)` references `users (id)`.
- `unpick_tasks (movement_id)` references `stock_movements (id)`.

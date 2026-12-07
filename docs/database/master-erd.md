# Master ERD

This view follows the implemented PostgreSQL schema at `0023_customer_profile_details`. The latest revision adds two columns to `customer_profiles` and preserves its relationships. The [domain relationship diagrams](domain-relationships.md) show every mapped table and all same-domain foreign keys. Their final section lists cross-domain keys. The [physical data dictionary](master-data-dictionary.md) lists columns, constraints, indexes and mutation guards.

```mermaid
erDiagram
    LEGAL_ENTITIES ||--o{ STORES : operates
    USERS ||--o| CUSTOMER_PROFILES : owns
    USERS ||--o{ USER_ROLES : receives
    STORES o|--o{ USER_ROLES : scopes
    CUSTOMER_PROFILES ||--o{ CUSTOMER_ADDRESSES : saves
    STORES ||--o{ STORE_LISTINGS : publishes
    PRODUCT_VERSIONS ||--o{ STORE_LISTINGS : supplies
    PRODUCT_VERSIONS ||--o{ PRODUCT_MEDIA : illustrates
    PRODUCT_VERSIONS ||--o{ LOTS : identifies
    STORES ||--o{ LOTS : holds
    LOTS ||--o{ LOT_BIN_BALANCES : locates
    LOTS ||--o{ STOCK_MOVEMENTS : records
    CUSTOMER_PROFILES ||--o{ CARTS : owns
    CARTS ||--o{ CHECKOUT_QUOTES : prices
    CHECKOUT_QUOTES ||--o| ORDERS : references
    ORDERS ||--o{ ORDER_ITEMS : contains
    ORDERS ||--o{ RESERVATIONS : holds
    RESERVATIONS ||--o{ RESERVATION_LINES : contains
    RESERVATION_LINES ||--o{ RESERVATION_ALLOCATIONS : allocates
    LOT_BIN_BALANCES ||--o{ RESERVATION_ALLOCATIONS : sources
    ORDERS ||--o{ CAPACITY_ALLOCATIONS : reserves
    CAPACITY_WINDOWS ||--o{ CAPACITY_ALLOCATIONS : tracks
    ORDERS ||--o{ PAYMENT_ATTEMPTS : attempts
    PAYMENT_ATTEMPTS ||--o{ PAYMENT_CAPTURES : records
    PAYMENT_CAPTURES ||--o{ PAYMENT_REFUND_REQUESTS : refunds
    ORDERS ||--o| PICK_TASKS : prepares
    PICK_TASKS ||--o{ PICK_SCANS : records
    PICK_TASKS ||--o{ ORDER_BAGS : packs
    ORDERS ||--o| DELIVERY_TASKS : delivers
    DELIVERY_TASKS ||--o{ DELIVERY_ATTEMPTS : retries
    DELIVERY_ATTEMPTS ||--o| DELIVERY_PROOFS : verifies
    ORDERS ||--o| INVOICES : invoices
    INVOICES ||--o{ INVOICE_CREDIT_NOTES : adjusts
    ORDERS ||--o{ SUPPORT_CASES : concerns
    OUTBOX_EVENTS ||--o{ NOTIFICATION_RECORDS : delivers
```

The store scope runs through the order, stock, capacity, fulfilment, delivery and related operational records. Composite foreign keys carry store or version scope where the physical constraint requires it. The owning service also verifies customer ownership, store assignments and workflow authorization before a command. A quote preserves price, tax and delivery inputs. Historical references tie later documents and physical movements to the inputs accepted at the time.

## Deferred design

Full client screens, production merchant activation, live notification credentials and professionally reviewed fiscal launch settings remain separate deliverables. E-invoicing and e-way bill applicability require an operator decision after professional review. This ERD covers the backend tables and does not imply those launch approvals.

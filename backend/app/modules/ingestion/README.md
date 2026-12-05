# ingestion

Ingestion owns private object metadata and store-scoped evidence bundles. Revision `0008_catalogue_publication` implements authenticated uploads and downloads with generated object keys, byte limits, MIME checks and SHA-256 verification. Keep the configured bucket private and grant service credentials only the required object-prefix privileges.

Revision `0009_product_ingestion` adds store-scoped barcode lookup, supplier feed references, durable drafts and observations, private evidence attachment, human confirmation and revisioned offline synchronization. Submission builds or reuses the exact immutable catalogue version and hands it to Manager review.

Read [product ingestion](../../../../docs/database/product-ingestion-implementation.md) for API and schema details, and [provider configuration](../../../../docs/runbooks/ingestion-providers.md) for the authorized HTTPS adapter and integration test command. Live extraction, customer media and destructive retention cleanup remain separate work.

# catalogue

Catalogue owns products, sellable SKUs, barcode identity, supplier identities and versioned product and label records. Migration `0005_catalogue_base` creates these tables. It enforces at most one active owner per normalized barcode and prevents replacing persisted product and label versions in place.

Intake can call `find_barcode_candidate` for a validated GTIN or internal identifier. A match identifies a SKU.

Migration `0008_catalogue_publication` adds immutable material revisions and store-scoped product approvals, category publication policies, store listings and effective prices. The public catalogue reevaluates verified stock, price and label policy in PostgreSQL on every read. See [approval and publication](../../../../docs/database/catalogue-publication-implementation.md).

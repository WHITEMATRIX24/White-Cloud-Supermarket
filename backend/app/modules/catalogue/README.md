# catalogue

Product media uses private catalogue-media storage keys and an explicit Manager publication workflow. Uploads accept JPEG, PNG, and WebP within the size and dimension limits, discard source metadata, and re-encode the image before storage. A Manager with product approval and publication permissions can publish a reviewed image directly, including one they saved. The publication actor and prior approval history are retained. Product-data and authenticity approvals remain independent. Publication also requires a currently eligible store listing for the exact product version. Public responses expose opaque media IDs and sanitized image bytes.

Archiving removes the image from catalogue access and retains its approved history. Reconcile the catalogue-media prefix against `product_media.object_key` to identify unreferenced uploads after failed transactions. Review retention before any deletion. Authenticity evidence remains under its separate private prefix and workflow.

Catalogue owns products, sellable SKUs, barcode identity, supplier identities and versioned product and label records. Migration `0005_catalogue_base` creates these tables. It enforces at most one active owner per normalized barcode and prevents replacing persisted product and label versions in place.

Intake can call `find_barcode_candidate` for a validated GTIN or internal identifier. A match identifies a SKU.

Migration `0008_catalogue_publication` adds immutable material revisions and store-scoped product approvals, category publication policies, store listings and effective prices. The public catalogue reevaluates verified stock, price and label policy in PostgreSQL on every read. See [approval and publication](../../../../docs/database/catalogue-publication-implementation.md).

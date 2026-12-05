# authenticity

Authenticity owns append-only product-version and lot decision chains. Revision `0008_catalogue_publication` implements manual verification, hold, rejection and verified lot release. Each decision keeps its actor, scope, reason, risk reasons and private evidence bundle. Catalogue coordinates decisions with Inventory in a single transaction. See [approval and publication](../../../../docs/database/catalogue-publication-implementation.md).

# Combo types and local workflow

STANDARD and MANUFACTURER_COMBO use independently received SKU stock. PREASSEMBLED_COMBO can use supplier packs, or locally assembled output that starts blocked pending independent lot review.

## Virtual checkout

CUSTOM_COMBO and PROMOTIONAL_COMBO use approved, store-scoped component offers, never fictitious stock. Availability is the minimum of floor(component available / recipe quantity). Quotes expand bundles to ordinary component order lines and retain the parent SKU/name and price/recipe snapshot. Direct and bundled lines with the same SKU remain separate for pricing and refunds. Aggregate component demand is checked, SKU locks are sorted, the quote is rechecked and actual component units determine delivery capacity. Late combo payments are not reacquired.

Pricing uses proportional discount shares with deterministic paise rounding; integral unit prices are required. Promo supports one component with paid/free quantities and spreads the paid price over all units. Nested combos are not supported. ZERO_ONLY is the default policy. Reviewed custom combo PER_COMPONENT_INCLUSIVE mode supports configured inclusive component tax profiles and requires a tax-policy reference, but is a local/test pilot only and does not certify legal compliance or support tax-exclusive, composite, or mixed-supply-specific treatment.

## Manager recipes

Managers create drafts with generated internal SKUs and edit only draft recipes using a revision and reason. Approved, listed, received, or referenced products cannot be changed in place. A recipe editor is a contributor and cannot approve their own product. Virtual physical receipt is forbidden under the SKU lock. Product approval and price publication use existing separate workflows. Recipe changes are audited.

## Assembly

Assembly consumes explicit released component lots, creates an output lot with an independent assembly origin and earliest component expiry, records source-lot lineage and append-only stock movements, and quarantines output. It does not invent a supplier receipt. Full intact pending-pack reversal restores original source lots only if still safe; partial, sold, reviewed, or compromised packs are not reversible via this command. Independent LOT evidence review and release use the existing lot decision workflow. Both steps exclude the assembler and recheck component quantities, source custody, supplier activity, expiry and release status. Source safety holds, damage observations, expiry blocks and lot quarantine place dependent assemblies on safety hold for reconciliation. Restoring a source does not automatically clear downstream holds. Completed deliveries require separate follow-up. Assembly and virtual checkout remain local/test-only.

## Local fixtures and checks

Apply local_demo_combo_types.sql before local_demo_virtual_checkout.sql, only in a local demo database. Existing fixtures use synthetic approvals. Tests are rollback-only: python -m scripts.check_combo_recipes; python -m scripts.check_combo_checkout; python -m scripts.check_combo_assembly; python -m scripts.check_combo_tax. Production approval of fiscal treatment and complete lineage/recall handling are outstanding.

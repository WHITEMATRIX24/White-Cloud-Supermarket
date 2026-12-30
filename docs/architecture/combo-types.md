# Combo types and local workflow

STANDARD and MANUFACTURER_COMBO use independently received SKU stock. PREASSEMBLED_COMBO can use supplier packs, or locally assembled output that starts blocked pending independent lot review.

At final confirmation in Staff receiving, choose Manufacturer pack for a new sealed multipack sold as one unit. Use the outer barcode and MRP. Standard product is the default. Repeat deliveries and corrections preserve the existing SKU type. Managers cannot create or convert manufacturer packs through combo recipes.

## Virtual checkout

CUSTOM_COMBO and PROMOTIONAL_COMBO use approved, store-scoped component offers, never fictitious stock. Availability is the minimum of floor(component available / recipe quantity). Quotes expand bundles to ordinary component order lines and retain the parent SKU/name and price/recipe snapshot. Direct and bundled lines with the same SKU remain separate for pricing and refunds. Aggregate component demand is checked, SKU locks are sorted, the quote is rechecked and actual component units determine delivery capacity. Late combo payments are not reacquired.

Pricing uses proportional discount shares with deterministic paise rounding; integral unit prices are required. Promo supports one component with paid/free quantities and spreads the paid price over all units. Nested combos are not supported. For custom combos, the server looks up each component’s active reviewed inclusive tax profile and records its reference in the recipe audit. Missing or incompatible profiles block saving. PER_COMPONENT_INCLUSIVE remains a local/test pilot.

## Manager recipes

Managers create drafts with generated internal SKUs and edit draft recipes using a revision and reason. Approved, listed, received, or referenced products cannot be changed in place. Recipe changes are audited.

The Manager can price and publish a store-created virtual offer directly. This creates no product or lot approval. Every underlying SKU must remain independently approved, verified, priced and available in that store. A hold or an unavailable component blocks sales. Physical products and assembled stock retain separate maker and checker roles. Virtual physical receipt is forbidden under the SKU lock.

Single-product promotions reuse the source label and brand. The paid unit count determines the price. In the local checkout pilot, SAME_PRODUCT_INCLUSIVE uses the source product’s matching tax classification and inclusive profile for the discounted line. The free units still consume stock. Custom combos appear under Combos & Hampers. The combined MRP is the sum of the current component MRPs multiplied by the quantities. Each item retains its own food and manufacturer declarations. Published component photos are used until the Manager publishes dedicated offer artwork.

## Assembly

Assembly consumes explicit released component lots, creates an output lot with an independent assembly origin and earliest component expiry, records source-lot lineage and append-only stock movements, and quarantines output. It does not invent a supplier receipt. Full intact pending-pack reversal restores original source lots only if still safe; partial, sold, reviewed, or compromised packs are not reversible via this command. Independent LOT evidence review and release use the existing lot decision workflow. Both steps exclude the assembler and recheck component quantities, source custody, supplier activity, expiry and release status. Source safety holds, damage observations, expiry blocks and lot quarantine place dependent assemblies on safety hold for reconciliation. Restoring a source does not automatically clear downstream holds. Completed deliveries require separate follow-up. Assembly and virtual checkout remain local/test-only.

## Local fixtures and checks

Apply local_demo_combo_types.sql before local_demo_virtual_checkout.sql, only in a local demo database. Existing fixtures use synthetic approvals. Tests are rollback-only: python -m scripts.check_combo_recipes; python -m scripts.check_combo_checkout; python -m scripts.check_combo_assembly; python -m scripts.check_combo_tax. Production approval of fiscal treatment and complete lineage/recall handling are outstanding.


## Expired pack recovery

The local assembly pilot supports dismantling store-assembled packs with recorded component lots. Supplier packs, sealed manufacturer packs and virtual combos have no assembly inputs to recover. Packaging is recoverable only when tracked as a component.

1. In Staff, open **Receiver > Expired Stock > Review pack**. Confirm the pack quantity and choose **Dismantle and recover** or **Dispose entire pack**. Check only intact eligible items, attach a photo and submit. Each selection applies to all units of that component in the requested packs. Submit separate requests when packs differ in condition.
2. In Admin, open **Inventory > Damage & wastage > Adjustment and disposal requests**. An independent manager checks the photo and component list, adds a note and approves or rejects. Approval removes the packs and records component wastage and recoveries atomically. Keep recovered units physically separate in the indicated original bins.
3. In **Recovered items**, inspect each component batch. A manager independent of the requester, assembler and original receiver can release verified stock. Record wastage instead for items which cannot be released. Reusable verified items can go into a new assembly through the usual assembly and independent lot review.

The server derives quantities from immutable assembly inputs and the original batch size. The original lot, bin and expiry are retained. RECOVERY units cannot be moved by ordinary bin transfer or released by ordinary lot approval. The verification command checks source safety, expiry, supplier, release decision and bin again. Expiry-only source holds allow disposal of the expired output without clearing the hold. Other active safety holds prevent this path. No automatic replacement or retroactive recovery from completed disposals occurs.

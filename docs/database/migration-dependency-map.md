# Migration dependency map

Alembic uses one linear history. Each row follows the previous row and the revisions within each row run in increasing order. Apply `upgrade head` to a disposable database before upgrading an existing environment, then run `alembic check` against the migrated schema.

| Revisions | New schema and dependency |
| --- | --- |
| `0001_platform_serviceability`, `0002_identity_rbac`, `0003_staff_auth`, `0004_audit_events` | Stores and service areas, users and store assignments, staff credentials and session history, audited actions |
| `0005_catalogue_base`, `0006_inventory_receiving`, `0007_customer_otp` | Product history and suppliers, receipt-based stock, customer identities and challenges |
| `0008_catalogue_publication`, `0009_product_ingestion`, `0010_inventory_integrity` | Publication and lot verification, evidence and intake, bin custody, counts, adjustments and reconciliation |
| `0011_delivery_foundation`, `0012_commerce_foundation` | Owned address and service policy, workload windows, quotes, orders and reservations. PostgreSQL needs `btree_gist` for range constraints |
| `0013_payment_capture`, `0014_assisted_orders`, `0015_payment_accounting` | Payment events and capture, consent and collection due, refund accounting |
| `0016_fulfilment_picking`, `0017_rider_dispatch`, `0018_delivery_proof`, `0019_returns_and_cash`, `0020_fulfilment_resolution` | Pick and pack, dispatch, proof and verified collection, return custody and cash handover, short-pick adjustments and cancellation |
| `0021_notification_outbox`, `0022_business_operations` | Transactional notifications, support, offline refund review, media, invoice policy and documents, cess |
| `0023_customer_profile_details` | Nullable Customer display name and positive optimistic revision on existing profiles |

Test intended downgrades on disposable databases only. Later revisions contain audit, custody, payment and document history that can be lost when dropping tables. Restoring a compatible backup or applying a forward correction is preferable for a live recovery. See the [physical dictionary](master-data-dictionary.md) for constraints and triggers at the head and the [completion tracker](../architecture/phase-2-completion-tracker.md) for tested pairs.

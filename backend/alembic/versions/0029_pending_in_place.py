"""Allow only unsold, unapproved pending registrations to be corrected in place."""

from alembic import op

revision = "0029_pending_in_place"
down_revision = "0028_receiver_corrections"
branch_labels = None
depends_on = None


def upgrade():
    op.execute("""
    CREATE FUNCTION pending_catalogue_editable(vid uuid) RETURNS boolean
    LANGUAGE sql STABLE AS $$
    SELECT EXISTS (SELECT 1 FROM product_versions WHERE id=vid)
      AND NOT EXISTS (SELECT 1 FROM product_data_decisions
                      WHERE product_version_id=vid AND outcome <> 'CORRECTION_REQUESTED')
      AND NOT EXISTS (SELECT 1 FROM product_authenticity_decisions WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM lot_authenticity_decisions WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM store_listings WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM store_price_versions WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM order_items WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM reservation_lines WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM reservation_allocations WHERE product_version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM product_media WHERE version_id=vid)
      AND NOT EXISTS (SELECT 1 FROM lots WHERE product_version_id=vid AND
          (status <> 'PENDING' OR sellable_on_hand <> 0 OR reserved <> 0
           OR picked_for_orders <> 0 OR physical_on_hand <> blocked_on_hand
           OR safety_hold OR blocked_cause IS DISTINCT FROM 'RECEIVING'))
      AND NOT EXISTS (SELECT 1 FROM product_version_origins WHERE predecessor_id=vid)
    $$
    """)
    op.execute("""
    CREATE FUNCTION guard_pending_catalogue_update() RETURNS trigger LANGUAGE plpgsql AS $$
    DECLARE vid uuid;
    BEGIN
        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION 'Catalogue history cannot be deleted' USING ERRCODE='55000';
        END IF;
        PERFORM id FROM skus WHERE id=OLD.sku_id FOR UPDATE;
        IF TG_TABLE_NAME='product_versions' THEN
            vid := OLD.id;
            IF (NEW.id,NEW.sku_id,NEW.version,NEW.created_by,NEW.created_at,NEW.label_version_id)
                IS DISTINCT FROM
               (OLD.id,OLD.sku_id,OLD.version,OLD.created_by,OLD.created_at,
                OLD.label_version_id) THEN
                RAISE EXCEPTION 'Catalogue identity cannot change' USING ERRCODE='55000';
            END IF;
        ELSE
            IF (NEW.id,NEW.sku_id,NEW.version,NEW.created_by,NEW.created_at)
                IS DISTINCT FROM (OLD.id,OLD.sku_id,OLD.version,OLD.created_by,OLD.created_at) THEN
                RAISE EXCEPTION 'Label identity cannot change' USING ERRCODE='55000';
            END IF;
            SELECT id INTO vid FROM product_versions WHERE label_version_id=OLD.id;
            IF (SELECT count(*) FROM product_versions WHERE label_version_id=OLD.id) <> 1 THEN
                RAISE EXCEPTION 'Shared label cannot change' USING ERRCODE='55000';
            END IF;
        END IF;
        IF NOT pending_catalogue_editable(vid) OR NOT EXISTS (
            SELECT 1 FROM ingestion_drafts d JOIN product_data_decisions a
            ON a.id=d.correction_decision_id
            WHERE d.candidate_version_id=vid AND d.state='REVIEW'
              AND a.product_version_id=vid AND a.store_id=d.store_id
              AND a.outcome='CORRECTION_REQUESTED'
        ) THEN
            RAISE EXCEPTION 'Only pending correction details can change' USING ERRCODE='55000';
        END IF;
        RETURN NEW;
    END
    $$
    """)
    for table in ("product_versions", "product_label_versions"):
        op.execute(f"DROP TRIGGER {table}_immutable ON {table}")
        op.execute(f"""
            CREATE TRIGGER {table}_guard_pending
            BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION guard_pending_catalogue_update()
        """)
        op.execute(f"""
            CREATE TRIGGER {table}_immutable_truncate
            BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_catalogue_version_changes()
        """)


def downgrade():
    for table in ("product_versions", "product_label_versions"):
        op.execute(f"DROP TRIGGER {table}_guard_pending ON {table}")
        op.execute(f"DROP TRIGGER {table}_immutable_truncate ON {table}")
        op.execute(f"""
            CREATE TRIGGER {table}_immutable
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_catalogue_version_changes()
        """)
    op.execute("DROP FUNCTION guard_pending_catalogue_update()")
    op.execute("DROP FUNCTION pending_catalogue_editable(uuid)")

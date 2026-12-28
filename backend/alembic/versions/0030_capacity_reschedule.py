"""Permit an atomic pre-dispatch transfer of consumed capacity."""

from alembic import op

revision = "0030_capacity_reschedule"
down_revision = "0029_pending_in_place"
branch_labels = None
depends_on = None


def upgrade():
    op.execute("""
    CREATE FUNCTION guard_capacity_allocation() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION 'Capacity allocation history is immutable' USING ERRCODE='55000';
        END IF;
        IF (to_jsonb(NEW) - ARRAY['state','released_at']) IS DISTINCT FROM
           (to_jsonb(OLD) - ARRAY['state','released_at']) THEN
            RAISE EXCEPTION 'Capacity snapshots are immutable' USING ERRCODE='55000';
        END IF;
        IF OLD.state = 'RELEASED' THEN
            RAISE EXCEPTION 'Released capacity is immutable' USING ERRCODE='55000';
        END IF;
        IF OLD.state = 'CONSUMED' AND NOT (
            NEW.state = 'RELEASED' AND NEW.released_at IS NOT NULL
            AND EXISTS (SELECT 1 FROM orders o WHERE o.id=OLD.order_id
                AND o.store_id=OLD.store_id AND o.status IN ('PICKING','PACKED'))
            AND EXISTS (SELECT 1 FROM pick_tasks p WHERE p.order_id=OLD.order_id
                AND p.state IN ('PICKING','PACKED'))
        ) THEN
            RAISE EXCEPTION 'Consumed capacity can only transfer before dispatch'
                USING ERRCODE='55000';
        END IF;
        RETURN NEW;
    END;
    $$
    """)
    op.execute("""
    CREATE FUNCTION require_consumed_capacity_replacement() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
        IF NOT EXISTS (
            SELECT 1 FROM capacity_allocations a
            JOIN capacity_windows w ON w.id=a.window_id
            WHERE a.order_id=OLD.order_id AND a.store_id=OLD.store_id
              AND a.id<>OLD.id AND a.window_id<>OLD.window_id
              AND a.state='CONSUMED' AND a.orders=OLD.orders AND a.item_units=OLD.item_units
              AND w.starts_at>=NEW.released_at AND w.status='OPEN'
        ) THEN
            RAISE EXCEPTION 'Consumed capacity transfer requires a replacement slot'
                USING ERRCODE='55000';
        END IF;
        RETURN NULL;
    END;
    $$
    """)
    op.execute("""
    DROP TRIGGER commerce_snapshot_immutable ON capacity_allocations
    """)
    op.execute("""
    CREATE TRIGGER commerce_snapshot_immutable BEFORE UPDATE OR DELETE ON capacity_allocations
        FOR EACH ROW EXECUTE FUNCTION guard_capacity_allocation()
    """)
    op.execute("""
    CREATE CONSTRAINT TRIGGER consumed_capacity_replacement
        AFTER UPDATE ON capacity_allocations DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW WHEN (OLD.state='CONSUMED' AND NEW.state='RELEASED')
        EXECUTE FUNCTION require_consumed_capacity_replacement()
    """)


def downgrade():
    op.execute("""
    DROP TRIGGER consumed_capacity_replacement ON capacity_allocations
    """)
    op.execute("""
    DROP TRIGGER commerce_snapshot_immutable ON capacity_allocations
    """)
    op.execute("""
    DROP FUNCTION require_consumed_capacity_replacement()
    """)
    op.execute("""
    DROP FUNCTION guard_capacity_allocation()
    """)
    op.execute("""
    CREATE TRIGGER commerce_snapshot_immutable BEFORE UPDATE OR DELETE ON capacity_allocations
        FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot('state','released_at')
    """)

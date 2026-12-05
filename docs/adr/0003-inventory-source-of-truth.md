# ADR 0003: Inventory source of truth

Status: Accepted

PostgreSQL is authoritative. Redis must never store authoritative stock counters. Inventory movements are append-only; bucket counters and lot reservation allocations are updated atomically with the corresponding ledger events.

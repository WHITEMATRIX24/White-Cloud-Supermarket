# audit

Audit owns append-only operational events. Services call `record_event` in the transaction that commits the audited decision. Include an action, outcome, target, request identifier, and actor and store where applicable. Use only the approved facts for the event type and keep credentials, OTPs, token material and raw customer lookups out of recorded facts.

Migration `0004_audit_events` rejects updates, deletes and truncation of the audit table. Role assignment and revocation, known-account staff sign-in outcomes, refresh replay and logout write audit events. New modules can add their event types as they introduce durable business decisions.

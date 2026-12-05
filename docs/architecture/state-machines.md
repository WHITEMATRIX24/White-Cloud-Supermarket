# State machines

Transitions refer to the backend implementation at `0022_business_operations`. See [transaction contracts](transaction-contracts.md) for command guards, locks and recovery. Clients display committed state and do not advance these machines offline.

## Catalogue and inventory

```mermaid
stateDiagram-v2
    [*] --> CAPTURE
    CAPTURE --> REVIEW
    REVIEW --> CORRECTION
    CORRECTION --> REVIEW
    REVIEW --> SUBMITTED
    CAPTURE --> ABANDONED
    REVIEW --> ABANDONED
    CORRECTION --> ABANDONED
```

| Entity | States or decisions | Guards |
| --- | --- | --- |
| Ingestion draft | Capture, review, correction, submitted, abandoned | Store-scoped editors confirm evidence and expected revision. A submitted version and its history persist |
| Product data approval | Approval, correction or rejection recorded as decisions | An independent authorized reviewer reviews an exact version. Rework uses a version or decision history |
| Product authenticity | Verified, held or rejected decisions | Scoped reviewed evidence and maker-checker separation. Current hold can invalidate publication |
| Lot authenticity | Released, quarantined or rejected disposition | Same-version label and evidence must remain eligible. Inventory custody decides where physical units can move |
| Lot status | Pending, live, held, expired, rejected | Safety holds independently block additional allocation. Physical stock buckets reconcile to lot and bin counters |
| Stock custody | Blocked, sellable, reserved within sellable, picked, dispatched, returned to blocked | Ledger deltas are append-only. Picking keeps physical stock intact |
| Product media | Uploaded, approved, published, archived | Separate reviewer approves. Public retrieval also requires the exact currently eligible listing |

## Order, stock reservation, and capacity

```mermaid
stateDiagram-v2
    [*] --> PENDING_PAYMENT
    PENDING_PAYMENT --> PAYMENT_EXPIRED
    PENDING_PAYMENT --> CONFIRMED
    PENDING_PAYMENT --> CANCELLED
    PAYMENT_EXPIRED --> CONFIRMED
    PAYMENT_EXPIRED --> CANCELLED
    CONFIRMED --> PICKING
    CONFIRMED --> CANCELLED
    PICKING --> PACKED
    PICKING --> CANCEL_REQUESTED
    PACKED --> PICKING
    PACKED --> CANCEL_REQUESTED
    CANCEL_REQUESTED --> CANCELLED
    PACKED --> OUT_FOR_DELIVERY
    OUT_FOR_DELIVERY --> DELIVERED
    OUT_FOR_DELIVERY --> DELIVERY_FAILED
    DELIVERY_FAILED --> OUT_FOR_DELIVERY
    DELIVERY_FAILED --> RETURN_RECEIVED
    RETURN_RECEIVED --> CLOSED_FAILED
```

| Entity | Transition | Guard and effect |
| --- | --- | --- |
| Reservation | Active to firm, expired or released | Verified payment firms stock. Failed or expired holds release units. Late reacquisition creates a new generation |
| Firm reservation | Firm to released or closed | Cancellation returns physical picks before release. Dispatch closes the reservation after inventory movement |
| Capacity | Held to committed or released, then committed to consumed or eligible release | Confirm commits workload, first pick consumes it. Consumed workload stays historical |
| Order | Pending payment to confirmed, expired or cancelled | Verification, expiry or guarded cancellation. A specifically approved pay-at-door order becomes confirmed with collection due |
| Order | Expired to confirmed or cancelled | Confirm only after verified money and complete reacquisition within grace |
| Order | Picking and packed states through dispatch or cancellation | All required lines and bags must be sealed. Safety holds block dispatch and require scan-based work |
| Order | Out for delivery through delivered, failed and returned | Verified payment and OTP required for delivery. Returned orders await disposition and financial or support resolution |

## Financial, warehouse and support records

| Entity | Implemented state or lifecycle | Actor and effect |
| --- | --- | --- |
| Hosted attempt | Creating, open, failed, expired, captured | Provider confirms money independently of order progress. Failed or expired events cannot demote a capture |
| Payment view | Pending, paid, failed, expired, voided, collection due or failed, refund pending, partially refunded, refunded, refund failed | Derived from captured or collected money, attempt status and refund evidence |
| Refund request | Requested, processing, settled, review | Capture-level amount ceilings, one processing intent and stable provider idempotency |
| Pick task | Queued, assigned, picking, packed, cancelled | Confirmation queues. Store assignment and actual scans drive progress |
| Bag | Open, sealed, dispatched, voided | Seal scan confirms contents. Unpick invalidates affected bags |
| Delivery task | Queued, assigned, accepted, out for delivery, delivery failed, delivered, closed | Store manager assignment and actual Rider acceptance. Return intake can close delivery custody |
| Delivery attempt | Accepted, out for delivery, delivered, failed, cancelled | One active attempt per task. A retry creates a new attempt and does not repeat physical deduction |
| Return disposition | Keep blocked, sellable, missing reviewed | Only inspected eligible units restore sellable custody |
| Cash settlement | Verified, variance, variance resolved | A different reviewer resolves a variance. Customer cash history stays intact |
| Support case | Open, under review, waiting customer, resolution proposed, escalated, resolved, closed | Store and handler scope. Recorded remedies must settle before resolution |
| Notification | Pending, submitted, delivered, failed, review | Provider submission and verified reports are separate observations |
| Outbox event | Pending, leased, done, dead | Worker lease and bounded retry. Audited replay requires the operator to verify an unsent outcome |

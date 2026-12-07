# Phase 3.4 integration tracker

**Status: in progress.** The coordinated fixture uses real Customer and Staff client repositories, production Admin in a browser, and one FastAPI dataset. The checks below distinguish continuous scenario evidence from prior or component-level evidence.

| ID | Scenario | Verified evidence and remaining checks |
| --- | --- | --- |
| A | Store setup | Super Admin browser configured the entity, inactive store, coverage, hours, fee and capacity. Readiness passed before activation. Staff wire redeemed the Receiver enrollment and verified its store scope. Customer wire checked the new postcode. Supplier and bin references for B were seeded by the fixture. |
| B | Product onboarding | Staff drafted and submitted a package, then received it into blocked custody. Admin reviewed, approved, verified, released, priced and published the same version. Customer found the published version by category and search and checked price, MRP and quantity. Real private storage held the uploaded evidence. |
| C | Online order | Customer OTP, quote, one checkout, signed hosted capture, Admin reservation review, Staff pick/pack/dispatch/proof, delivery reconciliation and issued invoice used one order ID. Customer rendered a branded PDF. Native print and share dialogs still need device verification. |
| D | Assisted checkout | Staff and backend checks cover assisted sessions. Backend verifies cash and provider-confirmed UPI. The same hosted, cash and UPI orders still need tracing through all three clients, including settlement and variance review. |
| E | Concurrent checkout | Four PostgreSQL API checks paired online and assisted requests for final stock, final capacity, expiry and closure. They verified one winner at the shared stock and capacity limits, expiry denial, closure reconciliation and no duplicate order on accepted stock replay. Cross-client UI observations remain open. |
| F | Late capture | Backend regression verifies reacquisition with a new reservation generation and refund when recovery fails. Same-order Customer, Staff and Admin observations are open. |
| G | Shortage and partial refund | Backend regression takes a shortage through delivery, invoice and refund. Continuous Picker, Manager and Customer verification remains open. |
| H | Recall and safety hold | Backend regression covers quarantine, allocation and physical unpick protections. Continuous dispatch denial, Customer financial outcome and Admin exception history remain open. |
| I | Failed delivery and return | Staff and backend checks cover failed handoff, reattempt and blocked return receipt. Full sequence with independent disposition and financial closure in the same order remains open. |
| J | Support and financial resolution | Customer opened a case on the delivered C order. The Manager replied, hit the refund authority cap and escalated. A different MFA-verified Super Admin approved it. The local provider settled 500 paise through the refund processor. Customer read the reply, resolved case, settled refund and branded credit note for the same order. |
| K | Offline synchronization | Staff tests cover protected queues and replay. Customer cache checks cover staleness, capacity and owner/store/origin scope. Physical restart, interrupted upload and signed-out isolation across the complete scenario remain open. |
| L | Revocation and authorization | Tested Customer ownership, Receiver store denial and Admin MFA. Backend regression covers revocation and maker-checker controls. Open-session denial across each affected app and every grant class remains to be demonstrated in one scenario. |
| M | Background work | Live Celery worker, Beat, S3 and Redis passed smoke checks. All six registered schedules ran twice through the real worker. Worker restart recovered task execution. A populated dataset for the full job, dead-letter and replay sequence remains open. |
| N | Controlled interruptions | An already-authenticated Admin request returned `200` before the disposable Redis stop and `503` during the outage. The restarted worker and private-storage check passed after Redis restarted. The coordinated matrix for client response loss, storage interruption and payment adapter failures remains open. |

| Completion gate | Status |
| --- | --- |
| All three clients share a versioned backend | Verified in A–C at browser and Flutter repository level |
| Remaining Customer implementation | Server search, category hierarchy, profile, preferences, inbox, credit-note details, PDF actions and bounded cache implemented. See report for device and cold-start limits. |
| A–N and reconciliation | Open for the remaining continuous scenarios above |
| Reproducible startup | [Windows CMD runbook](../runbooks/system-integration.md) |
| External dependencies | Live SMS, payment and provider settlement remain environment dependencies. iOS runtime needs macOS and Xcode. |

[Implementation and verification report](phase-3-4-integration-report.md)

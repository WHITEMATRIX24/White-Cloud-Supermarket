# Phase 3.4.1 redesign implementation

The first implementation slice updates all three running clients at the presentation layer. Customer Home places delivery, search and category filters ahead of larger product cards. Staff consolidates the role-scoped workspace context and gives the existing Receiver scanner a primary control. Admin groups its existing workspaces in collapsible sections and reorganizes its live dashboard around orders, task counts and review queues. The desktop sign-in has a dedicated brand panel. No new metrics, catalogue data or payment states are required for these changes.

[Navigation architecture](navigation-architecture.md) · [Visual audit](ui-ux-redesign-audit.md) · [Visual review index](visual-review-index.md)

The phase remains in progress. See the [tracker](ui-ux-redesign-tracker.md) for open implementation and verification gates.

## Checks for this slice

- Customer Flutter analysis and 26 unit and widget tests passed. Staff analysis and 38 unit and widget tests passed. Customer coverage includes narrow-width text scaling, catalogue search, cache recovery and checkout safeguards. Staff coverage includes store switching and offline draft isolation.
- Admin TypeScript, lint on changed files and the production build passed. An authenticated browser opened the redesigned dashboard, displayed real synthetic-store metrics and opened and closed the Finance navigation group.
- Shared logo derivations matched the generator. The shared token check verified 17 foreground/background pairs at 4.5:1 or better.

## Local preview

The running Admin preview uses `http://127.0.0.1:3080/login` with the existing synthetic UAT accounts and loopback code inbox. See the [system integration runbook](../runbooks/system-integration.md) for bringing up the local backend and launching the Customer and Staff applications against it. These previews are implementation evidence for the current slice. Full visual acceptance follows the remaining batches.

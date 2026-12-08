# Phase 3.4.1 redesign implementation

The first implementation slice updates all three running clients at the presentation layer. Customer Home places delivery, search and category filters ahead of larger product cards. Staff consolidates the role-scoped workspace context and gives the existing Receiver scanner a primary control. Admin groups its existing workspaces in collapsible sections and reorganizes its live dashboard around orders, task counts and review queues. The desktop sign-in has a dedicated brand panel. No new metrics, catalogue data or payment states are required for these changes.

[Navigation architecture](navigation-architecture.md) · [Visual audit](ui-ux-redesign-audit.md) · [Visual review index](visual-review-index.md)

The phase remains in progress. See the [tracker](ui-ux-redesign-tracker.md) for open implementation and verification gates.

## Workflow screens

- Customer onboarding pairs the official horizontal logo with original grocery imagery. Product details give the approved image and declarations more room. Cart and checkout keep totals close to the primary action, with a scrollable layout at large text sizes and short heights. Order history and tracking explain the server states in English and Spanish. Account groups address and notification options separately from support and company information.
- Staff puts the picking safety hold beside assigned stock and makes scanning the primary action for eligible allocations. Rider presents the destination and instructions together and labels collection and delivery confirmation at the existing workflow steps. Call Desk identifies the current work with headings for lookup, consent, catalogue, cart and quote read-back.
- Admin applies consistent status labels and table headings across operational records, shows a retry control with request errors, and gives record details and command review values distinct surfaces. The production browser test verifies the Platform link is visible to Super Admins and unavailable to Managers.

## Editorial image

The Customer app bundles `apps/customer-app/assets/editorial/grocery-welcome.webp`. It is a decorative onboarding photo at approximately 143 KB. Catalogue and product detail still use their approved product images.

> Photorealistic editorial photograph for White Cloud Supermarket customer onboarding. A reusable natural canvas grocery bag with leafy greens, tomatoes on the vine, limes and a small kraft pantry bag on a soft pale-lavender kitchen counter, with realistic window light, subtle indigo textile accent, tactile details and a clean premium grocery magazine composition. Landscape crop, entire group near center with space around it for narrow mobile cropping. No people, typography, logos, labels, watermarks, pricing or stock claims.

## Checks

- Customer Flutter analysis and 26 unit and widget tests passed. Staff analysis and 38 unit and widget tests passed. Customer coverage includes narrow-width text scaling, catalogue search, cache recovery and checkout safeguards. Staff coverage includes store switching and offline draft isolation.
- Admin TypeScript, lint on changed files and the production build passed. An authenticated browser opened the redesigned dashboard, displayed real synthetic-store metrics and opened and closed the Finance navigation group.
- Shared logo derivations matched the generator. The shared token check verified 17 foreground/background pairs at 4.5:1 or better.

## Local preview

The running Admin preview uses `http://127.0.0.1:3080/login` with the existing synthetic UAT accounts and loopback code inbox. See the [system integration runbook](../runbooks/system-integration.md) for bringing up the local backend and launching the Customer and Staff applications against it. These previews are implementation evidence for the current slice. Full visual acceptance follows the remaining batches.

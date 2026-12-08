# Phase 3.4.1 redesign implementation

The first implementation slice updates all three running clients at the presentation layer. Customer Home places delivery, search and category filters ahead of larger product cards. Staff consolidates the role-scoped workspace context and gives the existing Receiver scanner a primary control. Admin groups its existing workspaces in collapsible sections and reorganizes its live dashboard around orders, task counts and review queues. The desktop sign-in has a dedicated brand panel. No new metrics, catalogue data or payment states are required for these changes.

[Navigation architecture](navigation-architecture.md) · [Visual audit](ui-ux-redesign-audit.md) · [Visual review index](visual-review-index.md)

The phase remains in progress. See the [tracker](ui-ux-redesign-tracker.md) for open implementation and verification gates.

## Workflow screens

- Customer onboarding pairs the official horizontal logo with original grocery imagery. Product details give the approved image and declarations more room. Cart and checkout keep totals close to the primary action, with a scrollable layout at large text sizes and short heights. Order history and tracking explain the server states in English and Spanish. Account groups address and notification options separately from support and company information.
- Staff puts the picking safety hold beside assigned stock and makes scanning the primary action for eligible allocations. Rider presents the destination and instructions together and labels collection and delivery confirmation at the existing workflow steps. Call Desk identifies the current work with headings for lookup, consent, catalogue, cart and quote read-back. Manager inventory shows the selected queue and makes pending and stale statuses easier to spot.
- Admin applies consistent status labels and table headings across operational records, shows a retry control with request errors, and gives record details and command review values distinct surfaces. The production browser test verifies the Platform link is visible to Super Admins and unavailable to Managers.

## Editorial image

The Customer app bundles `apps/customer-app/assets/editorial/grocery-welcome.webp`. It is a decorative onboarding photo at approximately 143 KB. Catalogue and product detail still use their approved product images.

> Photorealistic editorial photograph for White Cloud Supermarket customer onboarding. A reusable natural canvas grocery bag with leafy greens, tomatoes on the vine, limes and a small kraft pantry bag on a soft pale-lavender kitchen counter, with realistic window light, subtle indigo textile accent, tactile details and a clean premium grocery magazine composition. Landscape crop, entire group near center with space around it for narrow mobile cropping. No people, typography, logos, labels, watermarks, pricing or stock claims.

## Checks

- Customer Flutter analysis and 26 unit and widget tests passed. Staff analysis and 38 unit and widget tests passed. Customer coverage includes narrow-width text scaling, catalogue search, cache recovery and checkout safeguards. Staff coverage includes store switching and offline draft isolation.
- Admin TypeScript, lint on changed files, 10 unit tests and the production build passed. An authenticated browser opened the redesigned dashboard and captured order, catalogue, inventory, fulfilment, delivery, support and platform views. The stock table and store operation form were also captured at 390 px.
- Both Flutter web release builds and both Android x86-64 debug builds passed. Direct Gradle commands selected JDK 17 because Flutter's default Java discovery selected JDK 25 on this workstation. The emulator installed both APKs. Staff sign-in, the Receiver workspace and Android's camera permission prompt were exercised with synthetic data.
- The coordinated base, D, E, F, G, H, I, K, L and M runs each passed Customer, Staff, Admin and fixture checks. Scenario M used a newly migrated PostgreSQL database, actual Celery and Beat, Redis and disposable object storage. Scenario N initially stopped during the storage-restart check when the fixture connected before storage was ready.
- Shared logo derivations matched the generator. The shared token check verified 17 foreground/background pairs at 4.5:1 or better.

## Local preview

Local previews use Customer at `http://127.0.0.1:3001`, Staff at `http://127.0.0.1:3002`, and Admin at `http://127.0.0.1:3116/login`. Use the existing synthetic UAT accounts and the loopback code inbox at `http://127.0.0.1:18051/__uat__/inbox`. The [system integration runbook](../runbooks/system-integration.md) describes how to recreate the backend and clients. The Android debug artifacts target the development emulator and its reverse proxy.

The previews retain the official White Cloud palette. The references informed the choice of grocery photography, task-first Staff controls and a denser Admin sidebar. The supplied master artwork and application-generated screenshots are indexed separately from the editable Figma studies in the [visual review index](visual-review-index.md).

## Six White Cloud references

- The Customer login uses the reference's indigo artwork, cart illustration, light card and teal action. Phone and code fields share the card. Authentication and first-time account creation both use verified phone OTP. Customer Home uses the branded header, catalogue search, category controls, product discounts derived from approved prices and a cart strip based on the actual cart.
- Staff presents the username, password and authenticator fields together. Its workspace cards describe and open the roles assigned by the server.
- Admin uses the illustrated sign-in composition, a dark sidebar, live queue charts, alert counts and a scoped order snapshot. Header search opens the current store's order board.
- Production analytics, staff biometrics and SMS on the Staff form require separate capability work. The reference's sample counts, revenue, reviews and service promises are illustrative. The implementations use the existing server data and permissions.

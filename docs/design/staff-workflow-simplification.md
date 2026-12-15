# Staff workflow simplification

Owner review is pending. The baseline uses the Staff working tree at the start of this task, a dedicated Pixel 7 Android emulator, and disposable PostgreSQL and Redis services with synthetic store data. Screenshots and fixture tooling are in the workspace’s `staff-workflow-verification` directory. The baseline preserves the pre-existing Staff changes in this checkout.

## Baseline task audit

Count a screen when the employee moves to a new page, step, or modal. Count an action tap when it advances the task. Field focus, typing, scrolling, camera aiming, sign-in and workspace selection are excluded. A slash separates required and optional fields. The counts below identify the defined simple path from code. Android observations are recorded separately so the numbers can be reproduced without treating source traces as device measurements.

| Role and task | Existing path | Repetition and exposed details |
| --- | --- | --- |
| Receiver, known product | Home → Scan → lookup result → supplier → version → bin → receipt fields → receipt confirmation. Seven surfaces after Home, eight action taps on the manual barcode path, four required fields (barcode, batch, units, MRP) and three optional receipt fields. | A match still requires selecting the product version from the whole list. The result displays internal identifiers and provider metadata. Receipt entry and final confirmation show overlapping information. |
| Receiver, new or changed label | Scan and look up → open or create draft → edit declarations, attach photos and confirm observed values → send draft to review → submit for review → return Home → Receive stock → select supplier, version and bin → enter and confirm receipt. | After submitting, the Receiver locates the same version again. The number of declaration fields, evidence actions and confirmations depends on the product, evidence and conflicts. Draft submission and receipt posting are distinct operations. |
| Picker/Packer, one confirmed order | Home → task queue → claim or open → allocation detail → Scan tab → confirm SKU, batch, bin and quantity → return to task → create bag → select accepted scan and quantity → scan bag label to seal → finish packing. | The active allocation is displayed alongside every other allocation. The employee changes tabs to scan, then returns to pack. Packaging shows scan identifiers and several future actions before the order is ready. Physical identifiers still require a physical check. |
| Rider, one delivery attempt | Home → Deliveries → open assignment → accept → scan bags → dispatch → Cash tab for a pay-at-door order → collect or confirm payment → return to the delivery → request code → enter code → verify. A prepaid attempt omits the Cash tab. | The bag scanner and button duplicate one action. Pay-at-door work leaves the delivery. The cash message incorrectly says collection completes delivery. The actual delivery still requires proof. |
| Call-desk Agent, assisted order | Start new session → phone lookup → identity and consent with call reference → saved address → load catalogue → cart → quote and read-back → payment mode → place → session monitoring. | After the address is accepted, loading the catalogue requires a separate action. Cart, quote and consent remain bound to an agent session. Expired or changed quotes require a fresh quote and customer read-back. |
| Manager, exception decision | Home → Exceptions or Reviews → choose inventory, counts, requests, picks or deliveries → inspect affected record → select an authorized decision and provide its reason. | The first choice is a queue. An inventory safety banner is displayed before reviewing whether a safety hold exists. Some actions belong in Admin Web and require an explicit handoff. |
| Super Admin, platform handoff | Sign in with MFA → select global assignment → Home or Account. | The mobile Home has no task or location for platform work. Platform actions belong in Admin Web. |

## Required safeguards

- Staff see the verified role and store from their current assignment. Commands use the existing permissions, idempotency and revision checks.
- The product and batch must be identified separately. Receiving puts stock on hold. Independent approval and release stay with the authorized reviewer.
- Picking requires a verified SKU, batch and bin, and bag sealing requires the actual bag label. Shortages and safety holds remain visible while the task is paused.
- Collection and delivery proof use separate server operations. A UPI request becomes a confirmed payment only after provider verification. Delivery completes after verified proof.
- Permitted drafts and counts can be retained offline. Unsynchronized data stays pending until the server accepts it.

## Updated workflows

### Receiving

```mermaid
flowchart LR
  scan["Scan or enter barcode"] --> match{"Approved match and unchanged label?"}
  match -->|"Yes"| receipt["Review product and enter receipt details"]
  match -->|"New or changed"| draft["Capture label evidence and confirm declarations"]
  draft --> submit["Submit product for review"]
  submit --> receipt
  receipt --> post["Post receipt"]
  post --> hold["Stock held for independent verification"]
```

The receipt keeps the product selected from the barcode match or submitted draft. Supplier and bin selections happen inside the receipt. Use the same form to retry if the first submission has an uncertain result.

### Picking and packing

```mermaid
flowchart LR
  task["Claim or resume order"] --> pick["Verify the next item, batch and bin"]
  pick -->|"Stock missing"| shortage["Report shortage for resolution"]
  shortage -->|"Replacement allocated"| pick
  pick -->|"More items"| pick
  pick -->|"Picking complete"| bag["Create bag and add accepted picks"]
  bag --> seal["Verify label and seal bag"]
  seal --> finish["Finish packing"]
  finish --> rider["Ready for Rider assignment"]
```

Picking and packing share one order page. The page advances from the server-accepted scan to the next item. Safety holds and physical unpick work pause picking.

### Rider

```mermaid
flowchart LR
  open["Open and accept delivery"] --> bags["Scan required bags"]
  bags --> dispatch["Start delivery"]
  dispatch --> due{"Payment due?"}
  due -->|"Yes"| collect["Record cash or verify UPI"]
  due -->|"Paid already"| code["Send delivery code"]
  collect -->|"Payment verified"| code
  code --> verify["Verify delivery code"]
  verify --> done["Delivery verified"]
  dispatch -->|"Delivery failed"| fail["Record failure reason"]
  fail --> handoff["Manager review or return to Receiving"]
```

Collection and proof appear on the delivery page as separate steps. Cash settlement history is available separately.

### Call Desk

```mermaid
flowchart LR
  lookup["Find customer and record consent"] --> address["Choose saved address"]
  address --> cart["Catalogue loads and agent builds cart"]
  cart --> quote["Read back fresh quote"]
  quote --> payment["Choose allowed payment"]
  payment --> order["Place order"]
  order --> monitor["Monitor order or payment"]
```

Resuming an active session restores the cart and loads the catalogue. Enter the call reference once when recording consent.

### Store Manager

```mermaid
flowchart LR
  home["Open Staff Manager workspace"] --> queue["See safety holds and pending decisions"]
  queue --> review["Open affected record"]
  review --> reason["Choose authorized action and enter reason"]
  reason --> result["Confirm and refresh review"]
  review --> web["Admin Web for catalogue, assignments and other web actions"]
```

The inventory queue puts current safety holds first and pending actions ahead of history. Failed deliveries and pick shortages have direct entry points from Home.

### Super Admin

```mermaid
flowchart LR
  auth["Sign in with MFA"] --> scope["Choose global assignment"]
  scope --> home["See Admin Web handoff"]
  home --> account["Review account or switch assignment"]
  home --> web["Open Admin Web for platform work"]
```

The Staff workspace displays the global assignment and points to Admin Web for managing stores, access and policies.

## Comparison

These counts use the same action-tap convention as the baseline. They describe the changed segment of each workflow. For paths with variable lines, bags or reviews, repeat the corresponding action as required.

| Task segment | Before | After | Manual entry |
| --- | --- | --- | --- |
| Approved product from scan to posted receipt | 7 surfaces after Home and 8 action taps on the manual barcode path | 5 surfaces after Home and 8 action taps on the same path. Staff open the supplier and bin selectors from the receipt form and can revisit either without losing their work. | Barcode, batch, quantity and printed MRP. Purchase reference and dates remain available. |
| Post a receipt using a submitted product draft | Select the product version again in the receiving flow | The receipt opens from the draft with its product version selected | The purchase reference carries over when present. |
| Confirm one pick and return to packing | Open Scan, open the confirmation and return to the task | Open the confirmation on the active task. The next item or packing appears after acceptance. | SKU, batch and bin can each be scanned or entered. Quantity defaults to one when one unit remains. |
| Collect payment due and proceed to delivery proof | Open Cash and return to Deliveries | Both steps appear on the delivery page, saving two navigation taps | Cash confirmation or UPI verification, then the recipient's code. |
| Start shopping after choosing a saved address | Tap to load the catalogue | The catalogue loads automatically, saving one tap | No repeated customer or address entry. |
| Open a Manager exception category from Home | Open Exceptions or Reviews and select the relevant category | Direct links to inventory, delivery and picking work | The selected decision still requires its reason. |
| Find the Super Admin workspace for platform work | Staff Home displays the assignment | Staff Home also identifies Admin Web as the destination | MFA and authorized assignment selection apply. |

## Android screenshots

| Role | Baseline | Updated |
| --- | --- | --- |
| Receiver | [Supplier selection](../../../staff-workflow-verification/evidence/before-receiver-suppliers.png) | [Receipt posted](../../../staff-workflow-verification/evidence/after-receiver-posted.png) |
| Picker/Packer | [Home](../../../staff-workflow-verification/evidence/before-picker_packer.png) | [Active pick](../../../staff-workflow-verification/evidence/after-picker-active.png) · [Packed order](../../../staff-workflow-verification/evidence/after-picker-packed.png) |
| Rider | [Home](../../../staff-workflow-verification/evidence/before-rider.png) | [Dispatched order](../../../staff-workflow-verification/evidence/after-rider-dispatched.png) · [Delivery code step](../../../staff-workflow-verification/evidence/after-rider-proof.png) |
| Call-desk Agent | [Home](../../../staff-workflow-verification/evidence/before-call_desk_agent.png) | [Catalogue after address selection](../../../staff-workflow-verification/evidence/after-call-desk-catalogue.png) · [Pay-at-door order placed](../../../staff-workflow-verification/evidence/after-call-desk-placed.png) |
| Manager | [Home](../../../staff-workflow-verification/evidence/before-manager.png) | [Reviews](../../../staff-workflow-verification/evidence/after-manager-reviews.png) |
| Super Admin | [Global workspace](../../../staff-workflow-verification/evidence/before-super_admin.png) | [Admin Web handoff](../../../staff-workflow-verification/evidence/after-super_admin.png) |

## Verification

- Flutter formatting and static analysis passed, and the debug APK built for the Pixel emulator.
- Eleven focused Flutter tests and 112 backend regression tests passed. The fulfilment suite was also rerun with the scan label fields, and a targeted assertion confirmed that reopening a fully picked order retains the product, batch and bin.
- All five restored Staff integration scenarios passed against an isolated FastAPI, PostgreSQL and Redis fixture. They exercised assisted checkout, packing and paid delivery proof, failed delivery and returned custody, recall and unpick, product review and blocked receiving, and encrypted offline recovery with stale count review.
- The Android UI recorded a blocked stock receipt and showed its server receipt reference. It also claimed a pick task, accepted the entered physical identifiers, packed and sealed a bag, then dispatched the order as the Rider and requested its delivery code. The captured role screens use synthetic data.
- The scan labels are part of the pick work response so they remain available after the order is reopened. The Staff decoder accepts older responses that omit the display fields.
- FastAPI generated the updated accepted-scan schema exactly. The complete OpenAPI comparison reported existing differences in the customer catalogue store fields.
- Android Call Desk verification recorded consent, loaded the catalogue after address selection, and placed a pay-at-door order. The app showed a confirmed order with payment due. The integration tests also verify payment collection and delivery proof.

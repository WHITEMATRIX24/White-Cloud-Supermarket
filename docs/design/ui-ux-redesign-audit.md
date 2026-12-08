# Phase 3.4.1 visual audit

The redesign starts from Phase 3.4 acceptance commit `9517151` and the checked-out security checkpoint `0932154`. Uncommitted security, tooling and operator changes are outside the redesign checkpoint.

| Surface | Observation | Design response |
| --- | --- | --- |
| Customer | The native entry screen has a padded brand block. Delivery is essential for useful results, but the catalogue placed that control inside the results after search. Product images had limited height. | Put delivery above search and category browsing. Use the official horizontal asset for the entry action. Allocate more product-card space to approved photography and keep price and package size visible. |
| Staff | The native sign-in uses a large logo panel. Workspace context is spread across the app bar, name, role chip and store. The Receiver camera action sits among small text links. | Consolidate assignment context and place the existing barcode camera in a full-width primary control with manual entry directly below. |
| Admin | The running Admin sign-in used a small compact wordmark and a centered card. The operations navigation put most links under a single heading. The overview emphasized ten equally weighted metric cards. | Use a responsive sign-in with a larger official mark on desktop. Group the existing links by work domain. Separate order and task totals from linked exceptions. |

The Android emulator showed startup delays and a system app-response dialog during baseline capture. Those frames are excluded as evidence of screen layout quality. The desktop Admin sign-in and emulator splash were captured directly from the running clients. See the [visual review index](visual-review-index.md).

The owner’s original `image.png` and preserved PNG are 742 × 527. The shared symbol crop has 141 × 91 source pixels and the horizontal crop has 485 × 103. The large native splash exposed the limits of the small raster crop. The Android native splash now caps high-density symbol magnification, and Flutter uses high-quality filtering for fractional sizes. A publisher-supplied SVG, PDF or larger original exported from the vector master would be needed to restore unavailable edge detail. The approved logo geometry, colors and artwork remain sourced from the original.

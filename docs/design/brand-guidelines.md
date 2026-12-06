# White Cloud Supermarket brand guidelines

## Official artwork

The operator provided the 742 × 527 PNG as `image.png`. The [preserved master](../../packages/brand/original/white-cloud-supermarket.png) is byte-identical to that file. Its SHA-256 is `4ec61eb38f9fd26783a05670498d6cd657454b60a55a584b3ca3b0c27bd6d998`.

The [full variant](../../packages/brand/derived/full.png) keeps the original layout, tagline, trademark, and indigo background. The [horizontal variant](../../packages/brand/derived/horizontal.png) crops the wordmark row and keeps the trademark. The [symbol](../../packages/brand/derived/symbol.png) crops the turquoise mark for small placements. The [print variant](../../packages/brand/derived/print.png) derives a grayscale imprint from the full artwork for use on white paper. The color variants preserve the supplied matte because the original has an opaque, slightly uneven background. High-density iOS and web icons upscale the same source pixels. A high-resolution or vector master would improve sharpness on larger placements.

| Placement | Treatment |
| --- | --- |
| Customer | Full artwork on onboarding, login and account. Use the available compact artwork in narrow headers and retain textual product and order information. |
| Staff | Use the same asset with a separate Staff label. Prioritize scanning, store context and readable task status. |
| Admin | Full artwork in expanded navigation and a verified symbol in its compact equivalent. Use separate accessible page titles. |
| Print | Keep the layout legible in grayscale with clear document numbers, statutory fields and barcode quiet zones. Apply branding at rendering time, preserving issued records. |

Proposed initial clear space is one-quarter of the mark height on all sides. Start verification at 144 logical pixels wide for the full wordmark and 32 for a separable compact mark. Increase the full-mark size whenever the tagline or trademark loses legibility. Use the original supplied background or a plain white surface for a verified transparent variant. Check the smallest render at actual scale.

## Shared palette and type

`packages/brand/tokens.json` contains the supplied provisional color values and proposed spacing and radius values. The light surface palette uses white, `#F7F8FA` and `#F3F2FA`. Use `#3A3987` on primary actions and `#252454` on text. Pair turquoise `#52C1C2` with deep indigo and reserve turquoise-on-white for decorative accents. Use semantic success, warning, error and information colors with an icon or status label. Use the supplied secondary text on white and the darker supporting foreground `#596980` on tinted surfaces. The darker warning foreground improves icon contrast.

Use platform system sans-serif fonts, hierarchical size and weight, and 48 logical pixel action targets. Use restrained card borders, consistent spacing and clear focus states. Give images alternative text where useful. Busy states have accessible status text and errors show a recovery action. Keep the checkout total and operational states legible in large text.

## Synchronization

Run `python packages/brand/sync_tokens.py` after editing the shared tokens. It updates Flutter constants, Android colors, and web manifest and theme colors. Run `python packages/brand/sync_artwork.py` with Pillow 13 to rebuild the derived master variants, customer app assets, Android legacy and adaptive icons, native splash images, iOS icon catalogues, web icons, and the private invoice renderer's bundled print mark. Both commands accept `--check` to detect drift. Keep Staff and Admin integrations on the same master and palette in their respective phases.

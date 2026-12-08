# White Cloud Supermarket brand guidelines

These guidelines are mandatory for Customer, Staff, and Admin work in Phase 3. Use the shared assets and tokens for every new screen, role, and platform integration.

## Official artwork

The operator supplied the 742 × 527 PNG as `image.png`. The [preserved master](../../packages/brand/original/white-cloud-supermarket.png) is byte-identical to that file. Its SHA-256 is `4ec61eb38f9fd26783a05670498d6cd657454b60a55a584b3ca3b0c27bd6d998`.

| Asset | Usage |
| --- | --- |
| [Full logo](../../packages/brand/derived/full.png) | Onboarding, sign-in, About, expanded Admin navigation, and other placements with room for the original layout, tagline, and trademark. |
| [Horizontal logo](../../packages/brand/derived/horizontal.png) | App headers, invoices with narrow mastheads, and loading screens. The crop preserves the wordmark and trademark. |
| [Symbol](../../packages/brand/derived/symbol.png) | Compact navigation, favicons, launcher icons, and splash artwork. Pair it with a visible or accessible product name. |
| [Monochrome print logo](../../packages/brand/derived/print.png) | Existing grayscale invoice rendering on white. Keep document fields and barcode quiet zones clear. |

Use the color artwork with its original indigo background. Preserve aspect ratio, color, and orientation. Keep clear space of one-quarter of the rendered mark height around standalone placements. Start at 180 logical pixels wide for the full logo and 144 for the horizontal logo. Use a symbol at 28 logical pixels or wider in the interface. Check the tagline and trademark at actual size. Launcher and favicon artwork uses separate platform padding and sizes. Give a meaningful standalone mark the name “White Cloud Supermarket.” Mark it decorative when adjacent text or the parent link provides the name.

The original has an opaque, slightly uneven matte. The color exports preserve those pixels. Android adaptive layers use transparency around the inset artwork for platform masking. The print export uses transparent grayscale. Use original artwork for any future derivation, with operator review for a different crop or source. Avoid tracing, recoloring, stretching, or AI reconstruction. Large iOS and web icons upscale the available raster. Use a higher-resolution or vector master if the operator supplies one.

Android 12 and later cap the splash symbol at 240 asset pixels inside the platform canvas to limit softening at higher densities. The shared Flutter image component applies high-quality filtering for fractional sizes. Use solid indigo from the token source behind the original color artwork on larger branded surfaces.

## Palette and typography

The [token source](../../packages/brand/tokens.json) defines both light and dark roles. The operator supplied the base palette. The tinted-surface foregrounds, dark palette, type scale, spacing, and sizes are supporting implementation decisions. Light is the default for Customer and Admin. Staff follows the device’s existing light or dark preference. In Admin and Staff dark mode, keep the same official color artwork and use the dark surface and foreground roles for surrounding controls.

| Role | Values and usage |
| --- | --- |
| Primary | Indigo `#3A3987` with white text for primary actions. Dark mode uses lavender `#BCB9FF` with deep indigo text. |
| Accent | Turquoise `#52C1C2` paired with deep indigo `#252454`. On white, reserve turquoise for decoration. |
| Surfaces | White `#FFFFFF`, canvas `#F7F8FA`, tinted surface `#F3F2FA`, and border `#E2E8F0`. Dark canvas `#16162C`, card `#20203B`, tint `#2C2B4F`, and border `#464562`. |
| Text | Deep indigo for primary text. Use `#64748B` on white and `#596980` on tinted light surfaces. Dark text uses `#F3F2FA` and dark supporting text uses `#C4C2D9`. |
| Status | Use green `#15803D`, amber `#D97706`, red `#DC2626`, and blue `#2563EB` for success, warning, error, and information. On tinted light backgrounds, use the darker amber `#9A4E00` and red `#B91C1C` for text and icons. Use the corresponding dark-mode roles on dark surfaces. |

Use the platform system sans-serif. Use 14 logical pixels for supporting text, 16 for body text, and 24 for section headings, with weight 400 for regular text and 600 for emphasis. Keep text scalable and preserve the reading order on narrow screens. Use the 4, 8, 16, 24, and 32 spacing scale, 12-pixel control corners, and 20-pixel card corners. Size primary and touch-critical controls to at least 48 logical pixels. Use visible keyboard focus, and pair status colors with readable text or clear icons. Loading states need a status label and recoverable errors need an action. Use the shared theme for new cards, buttons, inputs, dialogs, and navigation.

## App integration

| Surface | Foundation |
| --- | --- |
| Customer | Existing onboarding, sign-in, catalogue header, account, and order pages reference the shared Flutter mark. Existing status pills use the shared status component. Continue to keep product, price, availability, and order status legible at large text sizes. |
| Staff | Existing sign-in, Home, and account surfaces use the same Flutter package. Give Staff its own text identity while keeping the official artwork intact. Future scanning, store context and task status should use these shared roles. |
| Admin | The existing shell uses the web mark component in expanded navigation, the compact rail, and mobile surfaces. The same palette styles the existing component library in light and dark mode. Show “Admin” in the page title and keep page labels and operational states readable. |
| Print and messages | Use the grayscale mark for monochrome output, including the existing invoice renderer, with identifiers, statutory fields, and barcodes clearly readable. Apply artwork in the template renderer and preserve issued records. Use the official identity in future receipts, labels, and customer messages as their templates are implemented. |

Use the shared control, card, and text roles in existing application components for tables, empty states, skeletons, errors, and notifications. Use the tinted surface for skeletons and selected rows, supporting text for secondary details, and explicit status or recovery text in notifications. Keep table headings visible with keyboard navigation and use numbers alongside any chart or status color that conveys operational information.

## Asset maintenance

- Edit `packages/brand/tokens.json` and run `python packages/brand/sync_tokens.py` to regenerate the Flutter tokens, Admin CSS and theme-color metadata, Android XML, and Flutter web theme colors. The generator verifies designated foreground/background pairs at 4.5:1 or higher.
- Use Pillow 13 and run `python packages/brand/sync_artwork.py` after an approved artwork revision. It regenerates the shared artwork, Admin public logo and favicon, native launcher and splash assets, Flutter web icons, and the backend print logo.
- Use `white_cloud_brand` in both Flutter applications for `BrandMark`, `BrandStatus`, and `WhiteCloudTheme`. Use Admin’s `BrandMark` and generated CSS tokens in web components.
- Run both generators with `--check` during review. Check the smallest logo in the actual interface, narrow and wide layouts, the compact symbol, and the relevant light and dark surfaces. Validate native crop and splash behavior on the relevant platform before release.

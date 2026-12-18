"""Derive shared and platform artwork from the unmodified official PNG (requires Pillow)."""

import argparse
import json
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageOps

BRAND = Path(__file__).resolve().parent
REPO = BRAND.parent.parent
INVOICING = BRAND.parent.parent / 'backend/app/modules/invoicing'
INDIGO = (58, 57, 135)


def fitted(image, size, fraction=1, transparent=False):
    """Fit a centered mark on its original background or an adaptive icon layer."""
    mode = 'RGBA' if transparent else 'RGB'
    base = Image.new(mode, size, (0, 0, 0, 0) if transparent else INDIGO)
    limit = tuple(round(dimension * fraction) for dimension in size)
    mark = ImageOps.contain(image, limit, Image.Resampling.LANCZOS)
    base.paste(mark, ((size[0] - mark.width) // 2, (size[1] - mark.height) // 2))
    return base


def unmatte_indigo(image):
    """Remove the opaque INDIGO matte from the horizontal wordmark or symbol."""
    rgba = image.convert('RGBA')
    pixels = rgba.load()
    width, height = rgba.size
    bg_r, bg_g, bg_b = INDIGO
    cyan_r, cyan_g, cyan_b = (70, 206, 198)
    for y in range(height):
        for x in range(width):
            r, g, b, _ = pixels[x, y]
            if max(abs(r - bg_r), abs(g - bg_g), abs(b - bg_b)) <= 8:
                pixels[x, y] = (0, 0, 0, 0)
                continue
            if g > r + 14:
                alpha = max(0.0, min(1.0, (g - bg_g) / (cyan_g - bg_g)))
                if alpha <= 0.05:
                    pixels[x, y] = (0, 0, 0, 0)
                    continue
                pixels[x, y] = (cyan_r, cyan_g, cyan_b, round(alpha * 255))
            else:
                alpha = max(0.0, min(1.0, (r - bg_r) / (255 - bg_r)))
                if alpha <= 0.05:
                    pixels[x, y] = (0, 0, 0, 0)
                    continue
                pixels[x, y] = (255, 255, 255, round(alpha * 255))
    return rgba


def light_surface_wordmark(image):
    """Use the same transparent wordmark with readable ink on light surfaces."""
    mark = unmatte_indigo(image)
    pixels = mark.load()
    for y in range(mark.height):
        for x in range(mark.width):
            r, g, b, a = pixels[x, y]
            if a:
                ink = (8, 122, 113) if g > r + 14 else INDIGO
                pixels[x, y] = (*ink, a)
    return mark


def outputs():
    logo = Image.open(BRAND / 'original/white-cloud-supermarket.png').convert('RGB')
    if logo.size != (742, 527) or logo.getpixel((0, 0)) != INDIGO:
        raise ValueError('Review crop coordinates before using a different master')
    wordmark = logo.crop((116, 124, 601, 227))
    symbol = logo.crop((123, 133, 264, 224))
    yield BRAND / 'derived/full.png', logo
    yield BRAND / 'derived/horizontal.png', wordmark
    yield BRAND / 'derived/symbol.png', symbol
    yield BRAND / 'derived/horizontal-transparent.png', unmatte_indigo(wordmark)
    yield BRAND / 'derived/symbol-transparent.png', unmatte_indigo(symbol)
    # The master has an opaque indigo matte. Ignore small background artifacts
    # when generating a separate, high-contrast print rendition.
    distance = Image.new('L', logo.size)
    distance.putdata([
        min(255, round(max(0, max(abs(a - b) for a, b in zip(color, INDIGO)) - 24) * 2.3))
        for color in logo.get_flattened_data()
    ])
    bounds = distance.getbbox()
    if bounds is None:
        raise ValueError('Expected printable artwork in the master')
    print_mark = Image.new('RGBA', logo.size, (25, 25, 25, 0))
    print_mark.putalpha(distance)
    print_mark = print_mark.crop(bounds)
    yield BRAND / 'derived/print.png', print_mark
    yield INVOICING / 'brand_invoice.png', print_mark
    yield BRAND / 'derived/launcher.png', fitted(symbol, (512, 512), 0.74)
    yield BRAND / 'derived/android-adaptive.png', fitted(symbol, (432, 432), 0.55, transparent=True)
    yield BRAND / 'derived/splash.png', fitted(symbol, (336, 336), 0.65)
    yield BRAND / 'derived/ios-icon.png', fitted(symbol, (1024, 1024), 0.72)
    favicon = fitted(symbol, (48, 48), 0.86)
    yield BRAND / 'derived/favicon.ico', favicon
    admin = REPO / 'apps/admin-web'
    for name, image in [('full', logo), ('horizontal', wordmark), ('symbol', symbol)]:
        yield admin / f'public/brand/{name}.png', image
    yield admin / 'public/brand/horizontal-transparent.png', unmatte_indigo(wordmark)
    yield admin / 'public/brand/symbol-transparent.png', unmatte_indigo(symbol)
    yield admin / 'public/brand/horizontal-light-surface.png', light_surface_wordmark(wordmark)
    yield admin / 'src/app/favicon.ico', favicon
    for name in ('customer', 'staff'):
        yield from flutter_artwork(REPO / f'apps/{name}-app', symbol)


def flutter_artwork(app, symbol):
    res = app / 'android/app/src/main/res'
    for dpi, scale in [('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)]:
        legacy, layer, splash = (round(size * scale) for size in (48, 108, 112))
        yield res / f'mipmap-{dpi}/ic_launcher.png', fitted(symbol, (legacy, legacy), 0.76)
        yield res / f'drawable-{dpi}/brand_launcher_foreground.png', fitted(
            symbol, (layer, layer), 0.55, transparent=True
        )
        yield res / f'drawable-{dpi}/brand_splash.png', fitted(
            symbol, (splash, splash), 0.64, transparent=True
        )
        # Android 12 masks this image to the central region of its system icon.
        modern = round(288 * scale)
        yield res / f'drawable-{dpi}/brand_splash_system.png', fitted(
            symbol, (modern, modern), min(0.50, 240 / modern), transparent=True
        )

    ios = app / 'ios/Runner/Assets.xcassets'
    for item in json.loads((ios / 'AppIcon.appiconset/Contents.json').read_text())['images']:
        width = float(item['size'].split('x')[0]) * int(item['scale'][0])
        icon = fitted(symbol, (round(width), round(width)), 0.72)
        yield ios / 'AppIcon.appiconset' / item['filename'], icon
    for scale in (1, 2, 3):
        size = 112 * scale
        suffix = '' if scale == 1 else f'@{scale}x'
        yield ios / f'LaunchImage.imageset/LaunchImage{suffix}.png', fitted(
            symbol, (size, size), 0.65
        )
    for size in (192, 512):
        yield app / f'web/icons/Icon-{size}.png', fitted(symbol, (size, size), 0.74)
        yield app / f'web/icons/Icon-maskable-{size}.png', fitted(symbol, (size, size), 0.60)
    yield app / 'web/favicon.png', fitted(symbol, (48, 48), 0.86)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    for path, image in outputs():
        encoded = BytesIO()
        if path.suffix == '.ico':
            image.convert('RGBA').save(
                encoded, format='ICO', sizes=[(16, 16), (32, 32), (48, 48)]
            )
        else:
            image.save(encoded, format='PNG', optimize=True)
        if args.check:
            if not path.is_file() or path.read_bytes() != encoded.getvalue():
                raise SystemExit(f'{path.relative_to(BRAND.parent.parent)} is out of date')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(encoded.getvalue())


if __name__ == '__main__':
    main()

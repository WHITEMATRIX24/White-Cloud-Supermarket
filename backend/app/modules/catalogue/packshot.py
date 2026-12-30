"""Generate pack shots without redrawing labels or changing product colours."""
import logging
from functools import lru_cache
from io import BytesIO
from pathlib import Path
from threading import Lock

from PIL import Image, ImageChops, ImageFilter, ImageOps

_log = logging.getLogger(__name__)
_inference = Lock()


@lru_cache(maxsize=1)
def _session():
    from rembg import new_session

    return new_session("u2netp", providers=["CPUExecutionProvider"])


def _cutout(photo):
    # No network access in the upload path. Use the model provisioned at build time.
    if not (Path.home() / ".rembg/models/u2netp/u2netp.onnx").is_file():
        return None
    try:
        import cv2
        import numpy as np
        from rembg import remove

        with _inference:
            mask = remove(photo, session=_session(), only_mask=True).convert("L")
        pixels = np.asarray(mask)
        binary = (pixels > 128).astype("uint8")
        x, y, w, h = cv2.boundingRect(binary)
        if not 0.08 < binary.mean() < 0.90 or min(w, h) < 40:
            return None
        if x < 2 or y < 2 or x + w >= photo.width - 1 or y + h >= photo.height - 1:
            return None
        # Fill interior holes so a white logo or label cannot become transparent.
        contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        filled = np.zeros_like(binary)
        cv2.drawContours(filled, contours, -1, 255, cv2.FILLED)
        # Only discard a plain neutral backdrop. Colour or detail outside the
        # predicted silhouette can be packaging surrounding a prominent logo.
        background = np.asarray(photo)[filled == 0]
        if not background.size:
            return None
        neutral = float(np.median(background))
        if np.mean(np.max(np.abs(background.astype("float32") - neutral), axis=1) > 24) > 0.01:
            return None
        alpha = cv2.GaussianBlur(np.maximum(filled, pixels), (3, 3), 0)
        return Image.composite(photo, Image.new("RGB", photo.size, "white"), Image.fromarray(alpha))
    except Exception:
        _log.warning("Pack cutout unavailable, using full photo", exc_info=True)
        return None


def _white_bounds(photo):
    diff = ImageChops.difference(photo, Image.new("RGB", photo.size, "white"))
    r, g, b = diff.split()
    mask = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v > 12 else 0)
    return mask.getbbox()


def render(data: bytes, *, segment: bool = False, size: int = 1200) -> bytes:
    with Image.open(BytesIO(data)) as source:
        photo = source.convert("RGB")
    photo.thumbnail((1800, 1800), Image.Resampling.LANCZOS)
    box = _white_bounds(photo)
    if segment and box == (0, 0, *photo.size) and min(photo.size) >= 200:
        cut = _cutout(photo)
        if cut is not None:
            photo = cut
            box = _white_bounds(photo)
    if box and min(box[2] - box[0], box[3] - box[1]) > 12:
        pad = max(3, round(max(photo.size) * 0.012))
        photo = photo.crop((max(0, box[0]-pad), max(0, box[1]-pad),
                            min(photo.width, box[2]+pad), min(photo.height, box[3]+pad)))
    target = round(size * 0.90)
    pack = ImageOps.contain(photo, (target, target), Image.Resampling.LANCZOS)
    if min(photo.size) >= 160:
        pack = pack.filter(ImageFilter.UnsharpMask(radius=0.85, percent=55, threshold=4))
    canvas = Image.new("RGB", (size, size), "white")
    x, y = (size-pack.width)//2, (size-pack.height)//2
    canvas.paste(pack, (x, y))
    return encode(canvas)


def encode(photo):
    buffer = BytesIO()
    photo.save(buffer, "WEBP", quality=92, method=4)
    return buffer.getvalue()


def resize(master: bytes, size: int) -> bytes:
    if size == 1200:
        return master
    with Image.open(BytesIO(master)) as source:
        return encode(source.resize((size, size), Image.Resampling.LANCZOS))

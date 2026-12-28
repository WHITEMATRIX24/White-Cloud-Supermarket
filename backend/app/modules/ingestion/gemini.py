import base64
import json
import logging
import re
from decimal import ROUND_HALF_UP, Decimal, InvalidOperation
from typing import Any

import httpx

from app.modules.ingestion.fields import FieldName, SuggestedField
from app.modules.ingestion.providers import (
    ProviderError,
    _append_suggested,
    _read_bounded_json,
)

logger = logging.getLogger(__name__)

_MODEL_RE = re.compile(r"^[A-Za-z0-9._-]{1,64}$")
_GEMINI_BASE_URL = "https://generativelanguage.googleapis.com/v1beta"
_ALLOWED_MIME_TYPES = frozenset({"image/jpeg", "image/png", "image/webp", "application/pdf"})
_SIMPLE_DECLARATIONS: tuple[FieldName, ...] = (
    "manufacturer",
    "importer",
    "country_of_origin",
    "storage_instructions",
    "consumer_care",
    "nutrition_basis",
    "serving_size",
    "veg_non_veg",
    "fssai",
)
_LIST_DECLARATIONS: tuple[FieldName, ...] = ("ingredients", "allergens", "may_contain")
_LOT_TEXT_FIELDS: tuple[FieldName, ...] = ("batch_no", "manufactured_printed", "expiry_printed")

_SYSTEM_PROMPT = (
    "You inspect retail product packaging images for a supermarket receiving desk. "
    "Extract ONLY details that are clearly legible on the package in the image. "
    "Never guess, infer, or invent missing information — leave unreadable or absent fields null. "
    "For allergens and may_contain, extract ONLY explicitly declared allergen statements. "
    "Use VEG, NON_VEG, or EGG for veg_non_veg when shown by symbol or text. "
    "For net_quantity and quantity_unit, separate amount and unit (e.g. '500' and 'g'). "
    "For mrp_rupees and pack_mrp_rupees, return the printed MRP as a decimal number in INR "
    "(for example 45.00), not paise. Return dates like YYYY-MM-DD when full day/month/year are "
    "visible, otherwise copy the printed date text verbatim."
)


def _str_schema(description: str) -> dict[str, Any]:
    return {"type": "STRING", "nullable": True, "description": description}


_RESPONSE_SCHEMA: dict[str, Any] = {
    "type": "OBJECT",
    "properties": {
        "name": _str_schema("Product name without brand or pack weight when shown separately."),
        "brand": _str_schema("Brand name on the package."),
        "variant": _str_schema("Flavour, variant, or pack style if stated."),
        "net_quantity": _str_schema("Numeric weight/volume/count as string, e.g. '500'."),
        "quantity_unit": _str_schema("Unit matching net_quantity, e.g. 'g', 'kg', 'ml', 'pcs'."),
        "mrp_rupees": {"type": "NUMBER", "nullable": True, "description": "Printed MRP in INR."},
        "is_packaged_food": {
            "type": "BOOLEAN",
            "nullable": True,
            "description": "True if packaged food/beverage, False for non-food, null if unclear.",
        },
        "manufacturer": _str_schema("Manufacturer name and address if printed."),
        "importer": _str_schema("Importer name and address if printed."),
        "country_of_origin": _str_schema("Country of origin."),
        "storage_instructions": _str_schema("Storage directions."),
        "consumer_care": _str_schema("Consumer care contact text."),
        "ingredients": {
            "type": "ARRAY",
            "nullable": True,
            "items": {"type": "STRING"},
            "description": "List of declared ingredients in order.",
        },
        "nutrition": {
            "type": "ARRAY",
            "nullable": True,
            "items": {
                "type": "OBJECT",
                "properties": {
                    "name": {"type": "STRING"},
                    "value": {"type": "STRING"},
                    "unit": {"type": "STRING"},
                    "percent_rda": {"type": "STRING", "nullable": True},
                },
                "required": ["name", "value", "unit"],
            },
            "description": "Nutrition facts rows.",
        },
        "nutrition_basis": _str_schema("Basis such as 'Per 100g' or 'Per serving (30g)'."),
        "serving_size": _str_schema("Serving size text."),
        "allergens": {
            "type": "ARRAY",
            "nullable": True,
            "items": {"type": "STRING"},
            "description": "Explicitly declared 'Contains' allergens.",
        },
        "may_contain": {
            "type": "ARRAY",
            "nullable": True,
            "items": {"type": "STRING"},
            "description": "Explicitly declared 'May contain' trace allergens.",
        },
        "veg_non_veg": _str_schema("One of VEG, NON_VEG, EGG if clearly shown."),
        "fssai": _str_schema("FSSAI license number if printed."),
        "batch_no": _str_schema("Printed batch or lot code."),
        "manufactured_printed": _str_schema("Printed manufacture/packed date."),
        "expiry_printed": _str_schema("Printed expiry or best-before date."),
        "pack_mrp_rupees": {
            "type": "NUMBER",
            "nullable": True,
            "description": "Lot-stamped MRP in INR if stamped next to batch/expiry.",
        },
        "confidence": {
            "type": "INTEGER",
            "nullable": True,
            "description": "Overall legibility confidence 0 to 100.",
        },
    },
}


def _clean_text(value: object, *, max_len: int = 500) -> str | None:
    if not isinstance(value, str):
        return None
    cleaned = value.strip()
    return cleaned[:max_len] if cleaned else None


def _parse_paise(value: object) -> int | None:
    if isinstance(value, bool) or not isinstance(value, (int, float, str)):
        return None
    try:
        amount = Decimal(str(value).strip())
    except (InvalidOperation, ValueError):
        return None
    if not amount.is_finite() or amount < 0 or amount > Decimal("20000000"):
        return None
    paise = int((amount * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))
    return paise if 0 <= paise <= 2_147_483_647 else None


def _parse_quantity(raw_qty: object, raw_unit: object) -> tuple[str, str] | None:
    unit = _clean_text(raw_unit, max_len=16)
    if unit is None or isinstance(raw_qty, bool) or raw_qty is None:
        return None
    try:
        qty = Decimal(str(raw_qty).strip()).quantize(Decimal("0.0001"))
    except (InvalidOperation, ValueError):
        return None
    if not qty.is_finite() or qty <= 0 or qty >= Decimal("100000000"):
        return None
    formatted = format(qty.normalize(), "f")
    return (formatted, unit) if len(formatted) <= 20 else None


def _parse_text_list(value: object) -> list[str]:
    if not isinstance(value, list):
        return []
    seen: set[str] = set()
    items: list[str] = []
    for entry in value:
        text = _clean_text(entry)
        if text and text not in seen:
            seen.add(text)
            items.append(text)
            if len(items) >= 100:
                break
    return items


def _parse_nutrition(value: object) -> list[dict[str, str | None]]:
    if not isinstance(value, list):
        return []
    rows: list[dict[str, str | None]] = []
    for entry in value:
        if not isinstance(entry, dict):
            continue
        name = _clean_text(entry.get("name"))
        raw_val = entry.get("value")
        val_text = (
            _clean_text(str(raw_val))
            if raw_val is not None and not isinstance(raw_val, (bool, dict, list))
            else None
        )
        unit = _clean_text(entry.get("unit"))
        if not (name and val_text and unit):
            continue
        percent_rda = entry.get("percent_rda")
        rda_text = (
            _clean_text(str(percent_rda))
            if percent_rda is not None and not isinstance(percent_rda, (bool, dict, list))
            else None
        )
        rows.append({"name": name, "value": val_text, "unit": unit, "percent_rda": rda_text})
        if len(rows) >= 100:
            break
    return rows


def _extract_response_text(payload: object) -> str:
    if not isinstance(payload, dict):
        raise ProviderError
    candidates = payload.get("candidates")
    if not isinstance(candidates, list) or not candidates:
        raise ProviderError
    first = candidates[0]
    if not isinstance(first, dict):
        raise ProviderError
    content = first.get("content")
    if not isinstance(content, dict):
        raise ProviderError
    parts = content.get("parts")
    if not isinstance(parts, list):
        raise ProviderError
    texts = [
        part["text"]
        for part in parts
        if isinstance(part, dict) and isinstance(part.get("text"), str)
    ]
    if not texts:
        raise ProviderError
    return "\n".join(texts)


def parse_gemini_fields(raw: object) -> list[SuggestedField]:
    """Convert a structured Gemini JSON response into schema-validated SuggestedFields."""
    if not isinstance(raw, dict):
        raise ProviderError
    raw_conf = raw.get("confidence")
    confidence = (
        max(0, min(raw_conf, 95))
        if isinstance(raw_conf, int) and not isinstance(raw_conf, bool)
        else 75
    )

    fields: list[SuggestedField] = []
    text_fields: tuple[tuple[FieldName, int], ...] = (
        ("name", 200),
        ("brand", 120),
        ("variant", 120),
    )
    for key, max_len in text_fields:
        if (text := _clean_text(raw.get(key), max_len=max_len)) is not None:
            _append_suggested(fields, key, text, confidence)

    if (qty := _parse_quantity(raw.get("net_quantity"), raw.get("quantity_unit"))) is not None:
        _append_suggested(fields, "net_quantity", qty[0], confidence)
        _append_suggested(fields, "quantity_unit", qty[1], confidence)

    mrp_fields: tuple[tuple[str, FieldName], ...] = (
        ("mrp_rupees", "mrp_paise"),
        ("pack_mrp_rupees", "pack_mrp_paise"),
    )
    for raw_key, target_key in mrp_fields:
        if (paise := _parse_paise(raw.get(raw_key))) is not None:
            _append_suggested(fields, target_key, paise, confidence)

    if isinstance(raw.get("is_packaged_food"), bool):
        _append_suggested(fields, "is_packaged_food", raw["is_packaged_food"], confidence)

    for key in _SIMPLE_DECLARATIONS:
        if (text := _clean_text(raw.get(key))) is not None:
            _append_suggested(fields, key, {"state": "CAPTURED", "value": text}, confidence)

    for key in _LIST_DECLARATIONS:
        if items := _parse_text_list(raw.get(key)):
            _append_suggested(fields, key, {"state": "CAPTURED", "value": items}, confidence)

    if rows := _parse_nutrition(raw.get("nutrition")):
        _append_suggested(fields, "nutrition", {"state": "CAPTURED", "value": rows}, confidence)

    for key in _LOT_TEXT_FIELDS:
        if (text := _clean_text(raw.get(key))) is not None:
            _append_suggested(fields, key, text, confidence)

    return fields[:40]


class GeminiLabelExtractor:
    """Multimodal Gemini Vision adapter implementing LabelExtractor for product packaging."""

    name = "gemini"

    def __init__(self, api_key: str, *, model: str, timeout_seconds: float = 10.0) -> None:
        cleaned_key = api_key.strip()
        if not cleaned_key or not _MODEL_RE.fullmatch(model):
            raise ProviderError
        self._api_key = cleaned_key
        self._model = model
        self.timeout_seconds = timeout_seconds

    async def extract(self, content: bytes, content_type: str) -> list[SuggestedField]:
        mime_type = content_type.split(";", 1)[0].strip().lower()
        if mime_type not in _ALLOWED_MIME_TYPES or not content:
            logger.warning("Gemini OCR rejected unsupported MIME type or empty evidence")
            raise ProviderError

        logger.info(
            "Gemini OCR started | Model=%s | MIME=%s | Bytes=%s | Timeout=%ss",
            self._model,
            mime_type,
            len(content),
            self.timeout_seconds,
        )

        url = f"{_GEMINI_BASE_URL}/models/{self._model}:generateContent"
        body = {
            "system_instruction": {"parts": [{"text": _SYSTEM_PROMPT}]},
            "contents": [
                {
                    "role": "user",
                    "parts": [
                        {
                            "inlineData": {
                                "mimeType": mime_type,
                                "data": base64.b64encode(content).decode("ascii"),
                            }
                        },
                        {
                            "text": (
                                "Extract all clearly readable product, compliance label, and lot "
                                "fields from this evidence file."
                            )
                        },
                    ],
                }
            ],
            "generationConfig": {
                "responseMimeType": "application/json",
                "responseSchema": _RESPONSE_SCHEMA,
                "thinkingConfig": {"thinkingLevel": "MINIMAL"},
            },
        }
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            "x-goog-api-key": self._api_key,
        }

        try:
            async with httpx.AsyncClient(
                follow_redirects=False,
                trust_env=False,
                timeout=self.timeout_seconds,
            ) as client:
                async with client.stream("POST", url, headers=headers, json=body) as response:
                    if response.status_code != 200:
                        try:
                            error_body = await _read_bounded_json(response, max_bytes=16384)
                            error = (
                                error_body.get("error", {}) if isinstance(error_body, dict) else {}
                            )
                            if not isinstance(error, dict):
                                error = {}
                            status = str(error.get("status", "UNKNOWN"))
                            message = str(error.get("message", "No error message returned"))
                            status = re.sub(
                                r"[\x00-\x1f\x7f]",
                                " ",
                                status.replace(self._api_key, "[REDACTED]"),
                            )
                            message = re.sub(
                                r"[\x00-\x1f\x7f]",
                                " ",
                                message.replace(self._api_key, "[REDACTED]"),
                            )
                            logger.error(
                                "Gemini OCR failed | HTTP=%s | Model=%s | Status=%s | Message=%s",
                                response.status_code,
                                self._model,
                                status[:80],
                                message[:1000],
                            )
                        except (ProviderError, ValueError, httpx.HTTPError, TypeError):
                            logger.error(
                                (
                                    "Gemini OCR failed | HTTP=%s | Model=%s | Error details "
                                    "unavailable"
                                ),
                                response.status_code,
                                self._model,
                            )
                        raise ProviderError
                    payload = await _read_bounded_json(response, max_bytes=524288)
        except httpx.TimeoutException as error:
            logger.warning(
                "Gemini OCR timed out | Model=%s | Timeout=%ss", self._model, self.timeout_seconds
            )
            raise TimeoutError from error
        except httpx.TransportError as error:
            logger.warning("Gemini extraction transport error: %s", type(error).__name__)
            raise ProviderError from error
        except ValueError as error:
            logger.warning("Gemini OCR received invalid response JSON | Model=%s", self._model)
            raise ProviderError from error

        try:
            parsed = json.loads(_extract_response_text(payload))
            fields = parse_gemini_fields(parsed)
        except (ValueError, ProviderError) as error:
            logger.warning("Gemini OCR could not parse structured output | Model=%s", self._model)
            raise ProviderError from error
        logger.info(
            "Gemini OCR completed | Model=%s | Suggested fields=%s", self._model, len(fields)
        )
        return fields

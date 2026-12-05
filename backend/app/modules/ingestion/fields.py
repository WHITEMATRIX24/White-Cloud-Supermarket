from decimal import Decimal
from typing import Literal
from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    JsonValue,
    TypeAdapter,
    field_validator,
    model_validator,
)

from app.modules.catalogue.versions import DeclarationKey, LabelContent, Text

CatalogueField = Literal[
    "name",
    "brand",
    "variant",
    "category_id",
    "tax_classification_id",
    "net_quantity",
    "quantity_unit",
    "mrp_paise",
    "is_packaged_food",
]
LotField = Literal["batch_no", "manufactured_printed", "expiry_printed", "pack_mrp_paise"]
FieldName = CatalogueField | DeclarationKey | LotField
LOT_FIELDS = {"batch_no", "manufactured_printed", "expiry_printed", "pack_mrp_paise"}
MATCH_FIELDS = {"name", "brand", "net_quantity", "quantity_unit", "mrp_paise"}
DECLARATION_FIELDS = {
    "manufacturer",
    "importer",
    "country_of_origin",
    "storage_instructions",
    "consumer_care",
    "ingredients",
    "nutrition",
    "nutrition_basis",
    "serving_size",
    "allergens",
    "may_contain",
    "veg_non_veg",
    "fssai",
}
_TEXT = TypeAdapter(Text)
_LABEL_FIELD = TypeAdapter(DeclarationKey)


class FieldValue(BaseModel):
    model_config = ConfigDict(extra="forbid")
    field: FieldName
    value: JsonValue

    @model_validator(mode="after")
    def normalize_value(self):
        field, value = self.field, self.value
        if field in DECLARATION_FIELDS:
            entries = value.get("value") if isinstance(value, dict) else None
            if isinstance(entries, list) and len(entries) > 100:
                raise ValueError("Too many label entries")
            key = _LABEL_FIELD.validate_python(field)
            content = LabelContent(is_packaged_food=False, declarations={key: value})
            self.value = content.model_dump(mode="json")["declarations"][field]
        elif field == "is_packaged_food":
            if not isinstance(value, bool):
                raise ValueError("Expected packaged-food classification")
        elif field in ("mrp_paise", "pack_mrp_paise"):
            if type(value) is not int or not 0 <= value <= 2_147_483_647:
                raise ValueError("Expected integer paise")
        elif field in ("category_id", "tax_classification_id"):
            if not isinstance(value, str):
                raise ValueError("Expected UUID")
            self.value = str(UUID(value))
        elif field == "net_quantity":
            if not isinstance(value, str) or len(value) > 20:
                raise ValueError("Expected decimal quantity as a string")
            try:
                quantity = Decimal(value)
            except ArithmeticError as error:
                raise ValueError("Invalid decimal quantity") from error
            if (
                not quantity.is_finite()
                or not 0 < quantity < 100_000_000
                or quantity.as_tuple().exponent < -4
            ):
                raise ValueError(
                    "Quantity requires a positive decimal with at most four decimal places"
                )
            self.value = format(quantity.normalize(), "f")
        else:
            self.value = _TEXT.validate_python(value)
        return self


class SuggestedField(FieldValue):
    confidence: int | None = Field(default=None, ge=0, le=100, strict=True)


class CandidateFields(BaseModel):
    model_config = ConfigDict(extra="forbid")
    fields: list[SuggestedField] = Field(default_factory=list, max_length=40)

    @field_validator("fields")
    @classmethod
    def distinct_fields(cls, fields: list[SuggestedField]) -> list[SuggestedField]:
        if len({field.field for field in fields}) != len(fields):
            raise ValueError("Each source can supply one value per field")
        return fields

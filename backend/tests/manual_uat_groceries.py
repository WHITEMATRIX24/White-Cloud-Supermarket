"""Shared sample groceries for the opt-in local operator fixture."""

from dataclasses import dataclass, replace
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path
from uuid import uuid4

from test_commerce_foundation import Shop, capture_notice, good, payment_webhook

from app.modules.catalogue import media
from app.modules.catalogue.models import (
    Category,
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
    SkuBarcode,
)
from app.modules.catalogue.publication_models import CategoryPublicationPolicy
from app.modules.identity.authorization import ActorContext
from app.modules.inventory.receiving import ReceiptLine, ReceiptSubmission, post_receipt
from app.modules.platform.models import Store

ART = Path(__file__).parent / "fixtures" / "groceries"
CATEGORIES = {
    "PRODUCE": "Fruits & Vegetables",
    "DAIRY": "Dairy & Breakfast",
    "SNACKS": "Snacks & Beverages",
    "STAPLES": "Staples & Cooking",
    "HOUSEHOLD": "Home & Cleaning",
    "PERSONAL": "Personal Care",
}


@dataclass(frozen=True)
class Grocery:
    code: str
    name: str
    category: str
    price: int
    mrp: int
    quantity: int
    unit: str
    stock: int
    picture: str | None = None


GROCERIES = (
    Grocery("BANANA", "Banana (Robusta)", "PRODUCE", 52, 90, 1, "kg", 48, "banana"),
    Grocery("APPLE", "Apple (Royal Gala)", "PRODUCE", 179, 249, 1, "kg", 36, "apple"),
    Grocery("MILK", "Fresh Whole Milk", "DAIRY", 56, 70, 1, "L", 60, "milk"),
    Grocery("ATTA", "Whole Wheat Atta", "STAPLES", 329, 495, 5, "kg", 24, "flour"),
    Grocery("CHIPS", "Sea Salt Potato Chips", "SNACKS", 40, 40, 100, "g", 30),
    Grocery("SOAP", "Aloe Hand Wash", "PERSONAL", 120, 120, 250, "ml", 28),
)
PACKAGED_FOOD = {
    "MILK": ("Whole milk", ["Milk"], "64", "100 ml (demo)"),
    "ATTA": ("Whole wheat", ["Wheat"], "340", "100 g (demo)"),
    "CHIPS": ("Potatoes, oil and salt", [], "540", "100 g (demo)"),
}


async def seed_groceries(shop: Shop, payment_secret: str) -> None:
    scenario = shop.scenario
    async with shop.sessions() as db:
        store = await db.get(Store, scenario.store)
        assert store is not None
        store.name = "White Cloud Central Store"
        household = await db.get(Category, scenario.category)
        assert household is not None
        household.name = CATEGORIES["HOUSEHOLD"]
        categories = {"HOUSEHOLD": household}
        for code, name in CATEGORIES.items():
            if code == "HOUSEHOLD":
                continue
            category = Category(code=f"DEMO-{code}", name=name)
            db.add(category)
            await db.flush()
            db.add(
                CategoryPublicationPolicy(
                    category_id=category.id,
                    min_shelf_life_days=1,
                    expiry_required=True,
                    declarations={},
                )
            )
            categories[code] = category
        category_ids = {code: category.id for code, category in categories.items()}
        original_version = await db.get(ProductVersion, scenario.version)
        assert original_version is not None
        tax_classification = original_version.tax_classification_id
        db.add(SkuBarcode(sku_id=scenario.sku, scheme="INTERNAL", normalized_code="DEMO-CLEANER"))
        await db.commit()

    products = {}
    for entry in GROCERIES:
        async with shop.sessions() as db:
            item = Product(created_by=scenario.maker)
            db.add(item)
            await db.flush()
            sku = Sku(product_id=item.id, sku_code=f"DEMO-{entry.code}")
            db.add(sku)
            await db.flush()
            db.add(SkuBarcode(sku_id=sku.id, scheme="INTERNAL", normalized_code=sku.sku_code))
            labels = {"manufacturer": "White Cloud Demo"}
            if entry.code in PACKAGED_FOOD:
                ingredient, allergens, energy, basis = PACKAGED_FOOD[entry.code]
                labels.update(
                    {
                        "ingredients": [ingredient],
                        "allergens": allergens,
                        "nutrition": [{"name": "Energy", "value": energy, "unit": "kcal"}],
                        "nutrition_basis": basis,
                        "veg_non_veg": "Vegetarian",
                        "fssai": "Demonstration label only",
                    }
                )
            label = ProductLabelVersion(
                sku_id=sku.id,
                version=1,
                is_packaged_food=entry.code in PACKAGED_FOOD,
                created_by=scenario.maker,
                declarations={
                    key: {"state": "CAPTURED", "value": value} for key, value in labels.items()
                },
            )
            db.add(label)
            await db.flush()
            version = ProductVersion(
                sku_id=sku.id,
                label_version_id=label.id,
                version=1,
                name=entry.name,
                brand="White Cloud Demo",
                category_id=category_ids[entry.category],
                tax_classification_id=tax_classification,
                net_quantity=Decimal(entry.quantity),
                quantity_unit=entry.unit,
                mrp_paise=entry.mrp * 100,
                created_by=scenario.maker,
            )
            db.add(version)
            await db.flush()
            received = await post_receipt(
                db,
                ActorContext(scenario.receiver),
                ReceiptSubmission(
                    store_id=scenario.store,
                    supplier_id=scenario.supplier,
                    client_event_id=uuid4(),
                    lines=[
                        ReceiptLine(
                            product_version_id=version.id,
                            bin_id=scenario.bin_id,
                            batch_no=f"TST-{entry.code}",
                            expires_on=date.today() + timedelta(days=30),
                            pack_mrp_paise=entry.mrp * 100,
                            quantity=entry.stock,
                        )
                    ],
                ),
            )
            sku_id, version_id = sku.id, version.id
            await db.commit()

        original_actor = scenario.actor
        try:
            scenario.actor = scenario.checker
            sample = replace(scenario, version=version_id, sku=sku_id, lot=received.lot_ids[0])
            good(await sample.approve())
            good(await sample.verify_product())
            verification = good(await sample.lot_action("verify"))
            good(await sample.lot_action("release", verification["decision_id"]))
            price = sample.price_body() | {
                "price_paise": entry.price * 100,
                "ends_at": (shop.at + timedelta(days=8)).isoformat(),
            }
            good(await sample.command(f"/manager/prices/{version_id}", price))
            good(
                await sample.command(
                    f"/manager/listings/{version_id}/enable", {"expected_revision": 1}
                )
            )
        finally:
            scenario.actor = original_actor

        if entry.picture is not None:
            image = media.normalize_image(
                "image/webp", (ART / f"{entry.picture}.webp").read_bytes()
            )
            async with shop.sessions() as db:
                uploaded = await media.upload_media(
                    db, scenario.store, version_id, scenario.maker, uuid4(), entry.name, 0, image
                )
                await media.change_media(
                    db, scenario.store, uploaded.id, scenario.checker, uuid4(), "approve"
                )
                await media.change_media(
                    db, scenario.store, uploaded.id, scenario.checker, uuid4(), "publish"
                )
                await db.commit()
        products[entry.code] = str(sku_id)

    for customer, lines in (
        (0, {"BANANA": 1, "APPLE": 1, "ATTA": 1}),
        (1, {"APPLE": 2, "MILK": 1}),
    ):
        cart = await shop.cart(qty=0, customer=customer)
        for code, quantity in lines.items():
            cart = good(
                await shop.request(
                    "POST",
                    f"/cart/{cart['id']}/items",
                    {
                        "sku_id": products[code],
                        "quantity": quantity,
                        "expected_revision": cart["revision"],
                    },
                    customer=customer,
                ),
            )
        if customer == 1:
            quote = good(
                await shop.request(
                    "POST",
                    "/checkout/quote",
                    {"cart_id": cart["id"], "expected_revision": cart["revision"]},
                    customer=customer,
                ),
                201,
            )
            order = good(await shop.place(quote, customer=customer), 201)
            attempt = good(
                await shop.request(
                    "POST", f"/orders/{order['id']}/payment-attempts", customer=customer
                ),
                201,
            )
            good(
                await payment_webhook(
                    shop, capture_notice(attempt, quote["payable_paise"]), payment_secret
                ),
                202,
            )

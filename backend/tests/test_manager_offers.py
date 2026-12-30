from itertools import product
from uuid import UUID, uuid4

from test_commerce_foundation import Shop, good
from test_commerce_foundation import scenario as base_scenario
from test_commerce_foundation import shop as base_shop
from test_publication import assert_problem

from app.modules.catalogue.admin_metrics import pending_review_count
from app.modules.catalogue.media import gallery_items
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import COMBO_CATEGORY_ID, ProductVersion
from app.modules.catalogue.publication import _round_combo_units
from app.modules.orders.packs import pack_summary

scenario = base_scenario
shop = base_shop


def test_combo_rounding_matches_all_possible_totals():
    for quantities, prices in [
        ((2, 1, 1), (7, 9, 5)),
        ((4, 6), (5, 3)),
        ((3, 7), (10, 9)),
        ((5, 8, 9), (4, 2, 6)),
        ((99, 100), (10, 10)),
        ((2,), (8,)),
    ]:
        def amount(units, quantities=quantities):
            return sum(q * n for q, n in zip(quantities, units, strict=True))

        possible = {amount(u) for u in product(*(range(p + 1) for p in prices))}
        total = amount(prices)
        for target in range(1, total + 1):
            result = _round_combo_units(quantities, prices, target, total)
            assert (result is not None) == (target in possible)
            if result is not None:
                assert amount(result) == target
                assert all(0 <= n <= p for n, p in zip(result, prices, strict=True))


def test_custom_gallery_keeps_recipe_order_and_skips_duplicates():
    combo, tea, cup, basket = uuid4(), uuid4(), uuid4(), uuid4()

    def photo(version, alt):
        return ProductMedia(
            id=uuid4(), version_id=version, alt_text=alt, checksum=alt,
            display_order=0, width=400, height=400,
        )

    rows = [
        photo(combo, "Hamper"), photo(tea, "Tea (front)"), photo(cup, "Cup (back)"),
        photo(basket, "Basket (front)"), photo(tea, "Tea (back)"),
    ]
    result = gallery_items(combo, [tea, tea, basket, cup], rows)
    assert [p.alt_text for p in result] == ["Hamper", "Tea (back)", "Cup (back)"]
    assert [p.display_order for p in result] == [0, 1, 2]


def test_pack_counts_and_partial_cancellations():
    sku = uuid4()
    snapshot = {
        "combos": [{"sku_id": str(sku), "quantity": 2}],
        "lines": [
            {"combo_sku_id": str(sku), "combo_name": "Tea set", "name": name, "quantity": qty}
            for name, qty in [("Tea", 4), ("Cup", 2)]
        ],
    }
    assert pack_summary(snapshot)[0].contents == ["2 × Tea", "1 × Cup"]
    assert pack_summary(snapshot, {sku}) == []


async def test_custom_hamper_has_one_customer_line_and_reserves_components(shop: Shop):
    s = shop.scenario
    body = {
        "product_type": "CUSTOM_COMBO",
        "components": [{"sku_code": "CLEANER", "quantity": 1, "free_quantity": 0}],
        "reason": "Order-time packing",
        "name": "Home hamper",
    }
    path = f"/v1/manager/stores/{s.store}/combo-recipes"
    old = await s.client.post(
        path,
        json=body | {"product_type": "PREASSEMBLED_COMBO"},
        headers={"Idempotency-Key": str(uuid4())},
    )
    assert_problem(old, 422, "USE_CUSTOM_COMBO")
    result = good(await s.client.post(path, json=body, headers={"Idempotency-Key": str(uuid4())}))
    version = result["product_version_id"]
    async with shop.sessions() as db:
        draft = await db.get(ProductVersion, UUID(version))
        assert draft.category_id == COMBO_CATEGORY_ID
        assert draft.mrp_paise == 5000
        assert draft.tax_classification_id is None
    edit = {
        "product_type": "CUSTOM_COMBO",
        "components": [{"sku_code": "CLEANER", "quantity": 2, "free_quantity": 0}],
        "expected_revision": result["revision"],
        "store_id": str(s.store),
        "reason": "Double the quantity",
    }
    headers = {"Idempotency-Key": str(uuid4())}
    edit_path = f"/v1/manager/products/{version}/combo-recipe"
    saved = good(await s.client.post(edit_path, json=edit, headers=headers))
    assert good(await s.client.post(edit_path, json=edit, headers=headers)) == saved
    good(await s.command(f"/manager/prices/{version}", s.price_body() | {"price_paise": 8000}))
    good(await s.command(f"/manager/listings/{version}/enable", {"expected_revision": 1}))
    s.sku = UUID(result["sku_id"])
    page = good(await s.client.get(
        "/v1/catalogue", params={"store_id": str(s.store), "category_id": str(COMBO_CATEGORY_ID)}
    ))
    assert [item["sku_id"] for item in page["items"]] == [str(s.sku)]
    assert page["items"][0]["mrp_paise"] == 10000
    assert len(page["items"][0]["component_labels"]) == 1
    quote = await shop.quote(qty=2)
    assert quote["packs"] == [
        {"name": "Home hamper", "quantity": 2, "sku_id": str(s.sku), "contents": ["2 × Cleaner"]}
    ]
    assert quote["lines"][0]["quantity"] == 4
    order = good(await shop.place(quote), 201)
    detail = good(await shop.request("GET", f"/orders/{order['id']}"))
    assert detail["packs"] == quote["packs"]
    assert detail["items"][0]["quantity"] == 4


async def test_manager_offer_to_checkout(shop: Shop):
    s = shop.scenario
    async with shop.sessions() as db:
        source = await db.get(ProductVersion, s.version)
        classification = str(source.tax_classification_id)
        pending = await pending_review_count(db, s.store)
        for index, state in enumerate(["PUBLISHED", "PUBLISHED", "UPLOADED"]):
            db.add(
                ProductMedia(
                    store_id=s.store,
                    version_id=s.version,
                    object_key=str(uuid4()),
                    checksum=str(index) * 64,
                    display_order=index,
                    alt_text=["Cleaner (front)", "Cleaner (back)", "Private (back)"][index],
                    width=400,
                    height=400,
                    size_bytes=2,
                    content_type="image/webp",
                    state=state,
                    uploaded_by=s.actor,
                )
            )
    body = {
        "product_type": "PROMOTIONAL_COMBO",
        "components": [{"sku_code": "CLEANER", "quantity": 3, "free_quantity": 1}],
        "reason": "Store promotion",
        "name": "Cleaner triple pack",
        "brand": "White Cloud",
        "category_id": str(s.category),
        "tax_classification_id": classification,
        "mrp_paise": 15000,
        "is_packaged_food": False,
    }
    path = f"/v1/manager/stores/{s.store}/combo-recipes"
    headers = {"Idempotency-Key": str(uuid4())}
    result = good(await s.client.post(path, json=body, headers=headers))
    assert good(await s.client.post(path, json=body, headers=headers)) == result
    version = result["product_version_id"]
    async with shop.sessions() as db:
        assert await pending_review_count(db, s.store) == pending
    detail = good(await s.client.get(f"/v1/manager/products/{version}?store_id={s.store}"))
    assert detail["manager_offer"] and detail["offer_available"] == 4
    assert detail["offer_price_paise"] == 9000
    assert detail["approval"] is None and detail["authenticity"] is None
    assert detail["label"]["declarations"]["manufacturer"]["state"] == "CAPTURED"
    assert set(detail["ineligibility"]) == {"LISTING_DISABLED", "PRICE_UNAVAILABLE"}
    prices = f"/manager/prices/{version}"
    assert_problem(await s.command(prices, s.price_body()), 422, "COMBO_PRICE_INVALID")
    good(await s.command(prices, s.price_body() | {"price_paise": 9000}))
    good(await s.command(f"/manager/listings/{version}/enable", {"expected_revision": 1}))
    media = good(
        await s.client.get(f"/v1/catalogue/product-media/{version}/items?store_id={s.store}")
    )
    assert [item["alt_text"] for item in media] == ["Cleaner (front)", "Cleaner (back)"]
    async with shop.sessions() as db:
        db.add(ProductMedia(
            store_id=s.store, version_id=UUID(version), object_key=str(uuid4()),
            checksum="a" * 64, display_order=0, alt_text="Triple pack", width=400,
            height=400, size_bytes=2, content_type="image/webp", state="PUBLISHED",
            uploaded_by=s.actor,
        ))
    gallery = good(
        await s.client.get(f"/v1/catalogue/product-media/{version}/items?store_id={s.store}")
    )
    assert [item["alt_text"] for item in gallery] == ["Triple pack", "Cleaner (back)"]
    original = s.sku
    s.sku = UUID(result["sku_id"])
    quote = await shop.quote()
    (line,) = quote["lines"]
    assert line["sku_id"] == str(original) and line["quantity"] == 3
    assert line["tax"]["gross_paise"] == 9000
    good(await s.command(f"/manager/listings/{s.version}/disable", {"expected_revision": 2}))
    assert not good(await s.public())["items"]

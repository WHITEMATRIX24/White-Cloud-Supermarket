import 'dart:convert';

import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

typedef CatalogueSnapshot = ({
  ShopPageData<Product> page,
  DateTime at,
  bool stale,
});

/// One bounded snapshot of public catalogue information. No auth or checkout data.
class CatalogueCache {
  CatalogueCache(this.store);
  final KeyValueStore store;
  static const _key = 'white-cloud.catalogue.v1';
  static const _lifetime = Duration(hours: 24);

  Future<void> save(
    String scope,
    ShopPageData<Product> page,
    DateTime checked,
  ) async {
    await store.setString(
      _key,
      jsonEncode({
        'scope': scope,
        'checked': checked.toUtc().toIso8601String(),
        'items': [
          for (final product in page.items.take(48))
            {
              'sku_id': product.id,
              'product_version_id': product.version,
              'name': product.name,
              'brand': product.brand,
              'category_id': product.categoryId,
              'variant': product.variant,
              'net_quantity': product.netQuantity,
              'quantity_unit': product.unit,
              'price_paise': product.price,
              'mrp_paise': product.mrp,
              'available': product.available,
              'label': {'declarations': <String, Object?>{}},
            },
        ],
      }),
    );
  }

  Future<CatalogueSnapshot?> read(String scope, DateTime now) async {
    try {
      final encoded = await store.getString(_key);
      if (encoded == null || encoded.length > 180000) return null;
      final raw = jsonObject(jsonDecode(encoded));
      if (raw['scope'] != scope) return null;
      final checked = DateTime.parse(raw['checked'] as String);
      final age = now.difference(checked);
      if (age.isNegative || age > _lifetime) return null;
      return (
        page: (
          items: rows(raw['items'], decodeProduct).take(48).toList(),
          next: null,
        ),
        at: checked,
        stale: true,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}

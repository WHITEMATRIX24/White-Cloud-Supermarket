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
  static const _storeKey = 'white-cloud.store.v1';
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

  Future<void> saveStore(
    String scope, {
    required String storeId,
    required String postalCode,
    required DateTime checked,
  }) async {
    await store.setString(
      _storeKey,
      jsonEncode({
        'scope': scope,
        'checked': checked.toUtc().toIso8601String(),
        'store_id': storeId,
        'postal_code': postalCode,
      }),
    );
  }

  Future<({String storeId, String postalCode, DateTime at})?> readStore(
    String scope,
    DateTime now,
  ) async {
    try {
      final encoded = await store.getString(_storeKey);
      if (encoded == null || encoded.length > 4096) return null;
      final raw = jsonObject(jsonDecode(encoded));
      if (raw['scope'] != scope) return null;
      final checked = DateTime.parse(raw['checked'] as String);
      final age = now.difference(checked);
      if (age.isNegative || age > _lifetime) return null;
      final storeId = raw['store_id'] as String?;
      final postalCode = raw['postal_code'] as String?;
      if (storeId == null || storeId.isEmpty || postalCode == null) {
        return null;
      }
      return (storeId: storeId, postalCode: postalCode, at: checked);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> clearScope(String scopePrefix) async {
    for (final key in [_key, _storeKey]) {
      try {
        final encoded = await store.getString(key);
        if (encoded == null) continue;
        final scope = jsonObject(jsonDecode(encoded))['scope'] as String?;
        if (scope != null &&
            (scope == scopePrefix || scope.startsWith('$scopePrefix/'))) {
          await store.remove(key);
        }
      } on Object {
        // Ignore malformed cache entries on clear.
      }
    }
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

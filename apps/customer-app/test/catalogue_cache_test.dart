import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/features/shopping/data/catalogue_cache.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'retains only bounded, recent public cards for the exact scope',
    () async {
      SharedPreferences.setMockInitialValues({});
      const scope = 'http://test/customer-one/store-one';
      const product = (
        id: 'sku',
        version: 'version',
        name: 'Product',
        brand: 'Brand',
        variant: null,
        categoryId: 'category',
        netQuantity: '100',
        unit: 'G',
        price: 4900,
        mrp: 5200,
        available: 2,
        declarations: <String, Declaration>{},
      );
      final checked = DateTime.utc(2026, 1, 2);
      final writer = CatalogueCache(await SharedPreferencesStore.create());
      await writer.save(scope, (
        items: List<Product>.filled(50, product),
        next: 'online-cursor',
      ), checked);

      final reader = CatalogueCache(await SharedPreferencesStore.create());
      final now = checked.add(const Duration(hours: 1));
      final saved = (await reader.read(scope, now))!;
      expect(saved.stale, isTrue);
      expect(saved.at, checked);
      expect(saved.page.items, hasLength(48));
      expect(saved.page.items.first.price, 4900);
      expect(saved.page.next, isNull);
      expect(
        await reader.read('http://test/customer-two/store-one', now),
        isNull,
      );
      expect(
        await reader.read('http://test/customer-one/store-two', now),
        isNull,
      );
      expect(
        await reader.read('http://other/customer-one/store-one', now),
        isNull,
      );
      expect(
        await reader.read(scope, checked.add(const Duration(hours: 25))),
        isNull,
      );

      const storeScope = 'http://test/customer-one';
      await writer.saveStore(
        storeScope,
        storeId: 'store-one',
        postalCode: '560001',
        checked: checked,
      );
      final savedStore = (await reader.readStore(storeScope, now))!;
      expect(savedStore.storeId, 'store-one');
      expect(savedStore.postalCode, '560001');
      expect(await reader.readStore('http://test/customer-two', now), isNull);
      expect(await reader.readStore('http://other/customer-one', now), isNull);
      expect(
        await reader.readStore(
          storeScope,
          checked.add(const Duration(hours: 25)),
        ),
        isNull,
      );

      await writer.clearScope(storeScope);
      expect(await reader.read(scope, now), isNull);
      expect(await reader.readStore(storeScope, now), isNull);
    },
  );
}

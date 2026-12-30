import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/checkout_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/l10n/gen/app_localizations.dart';

void main() {
  for (final mixed in [false, true]) {
    testWidgets('Unavailable cart line, mixed basket: $mixed', (tester) async {
      final cart = decodeCart({
        'id': 'basket',
        'address_id': 'home',
        'store_id': 'store',
        'revision': 2,
        'items': [
          {
            'sku_id': 'milk',
            'name': 'Milk',
            'category_id': 'dairy',
            'quantity': 3,
            'available': 0,
            'status': 'UNAVAILABLE',
            'advisory_price_paise': 4500,
          },
          if (mixed)
            {
              'sku_id': 'tea',
              'quantity': 1,
              'available': 4,
              'status': 'AVAILABLE',
              'advisory_price_paise': 1000,
              'current_price_paise': 1000,
            },
        ],
      });
      expect(cart.excludedSkus, ['milk']);
      expect(cart.purchasable.length, mixed ? 1 : 0);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartProvider.overrideWith((ref) async => cart),
            resolvedDeliveryProvider.overrideWith((ref) async => null),
            productProvider(('store', 'tea')).overrideWith(
              (ref) async => (
                id: 'tea',
                version: 'v1',
                storeId: 'store',
                name: 'Tea',
                brand: 'Brand',
                categoryId: 'drinks',
                variant: null,
                productType: 'STANDARD',
                comboContents: const <String>[],
                netQuantity: '1',
                unit: 'pack',
                price: 1000,
                mrp: 1000,
                available: 4,
                declarations: <String, Declaration>{},
              ),
            ),
            mediaProvider((
              'store',
              'v1',
            )).overrideWith((ref) async => <ProductMedia>[]),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CartPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Milk x 3'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('View similar products'), findsOneWidget);
      final button = tester.widget<CustomerPrimaryButton>(
        find.byType(CustomerPrimaryButton),
      );
      expect(button.onPressed != null, mixed);
      if (mixed) expect(button.label, 'Checkout available items');
    });
  }
}

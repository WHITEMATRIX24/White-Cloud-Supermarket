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
  for (final (mixed, availableOnly) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    testWidgets('cart availability mixed=$mixed availableOnly=$availableOnly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cart = decodeCart({
        'id': 'basket',
        'address_id': 'home',
        'store_id': 'store',
        'revision': 2,
        'items': [
          if (!availableOnly)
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
      expect(cart.excludedSkus, [if (!availableOnly) 'milk']);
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
                mrp: 1500,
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
      if (availableOnly) {
        expect(find.text('Move to favourites'), findsOneWidget);
        expect(find.text('Save ₹5'), findsOneWidget);
        expect(find.text('Proceed to checkout').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Increase quantity'), findsOneWidget);
        expect(find.text('₹10'), findsWidgets);
        await tester.tap(find.byTooltip('Search products'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);
        return;
      }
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

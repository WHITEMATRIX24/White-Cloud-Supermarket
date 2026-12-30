import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class _Shop extends Fake implements ShopRepository {
  @override
  Future<Result<ShopPageData<Product>>> catalogue(
    String? store, {
    String? after,
    String? search,
    String? category,
    ReadScope? scope,
  }) async => const Result.ok((items: <Product>[], next: null));
}

class _Commands extends Fake implements CartCommands {
  int count = 2;
  @override
  Future<Result<void>> quantity(Address address, String sku, int next) async {
    expect(sku, 'tea');
    expect(address.id, 'address');
    count = next;
    return const Result.ok(null);
  }
}

const DeliverySelection delivery = (
  postalCode: '123456',
  address: (
    id: 'address',
    revision: 1,
    isDefault: true,
    fields: (
      label: 'Home',
      recipient: '',
      phone: '',
      building: '',
      street: '',
      locality: '',
      city: '',
      state: '',
      postalCode: '123456',
      landmark: null,
      instructions: null,
      latitude: null,
      longitude: null,
    ),
  ),
  service: (
    storeId: 'store',
    serviceable: true,
    isOpen: true,
    hasCapacity: true,
    status: 'OPEN',
    reason: null,
    feePaise: null,
    window: null,
  ),
);
void main() {
  testWidgets(
    'Three columns, quick switch, expand and return to the same grid position',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesStore(
        await SharedPreferences.getInstance(),
      );
      final products = <Product>[
        for (var i = 0; i < 18; i++)
          (
            id: 'sku$i',
            version: 'v$i',
            storeId: 'store',
            name: 'Tea $i',
            brand: 'Test',
            categoryId: 'tea',
            variant: null,
            productType: 'STANDARD',
            comboContents: const <String>[],
            netQuantity: '100',
            unit: 'g',
            price: 5000,
            mrp: 6000,
            available: 4,
            declarations: const <String, Declaration>{},
          ),
      ];
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerIdProvider.overrideWithValue(null),
            keyValueStoreProvider.overrideWithValue(store),
            shopProvider.overrideWithValue(_Shop()),
            resolvedDeliveryProvider.overrideWith((ref) async => null),
            catalogueCategoriesProvider(null).overrideWith((ref) async => []),
            for (final p in products) ...[
              productProvider((null, p.id)).overrideWith((ref) async => p),
              mediaProvider(('store', p.version)).overrideWith(
                (ref) async => [
                  for (final side in ['front', 'back'])
                    (
                      url: Uri.parse('https://example.invalid/${p.id}/$side'),
                      alt: side,
                    ),
                ],
              ),
            ],
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(padding: const EdgeInsets.only(top: 24, bottom: 16)),
              child: child!,
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: CustomScrollView(
                controller: controller,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: CatalogueGrid(products: products, store: 'store'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Tea 0')).dy,
        tester.getTopLeft(find.text('Tea 2')).dy,
      );
      controller.jumpTo(200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tea 3'));
      await tester.pumpAndSettle();
      expect(find.text('Swipe up for details'), findsOneWidget);
      Finder thumb(String sku) => find.byKey(ValueKey('preview-$sku'));
      final center = tester.getCenter(thumb('sku3'));
      expect(center.dx, closeTo(195, 1));
      expect(tester.getCenter(thumb('sku0')).dy, greaterThan(center.dy));
      expect(
        tester.getCenter(thumb('sku1')).dy,
        greaterThan(tester.getCenter(thumb('sku0')).dy),
      );
      expect(
        tester.getSize(thumb('sku3')).height,
        greaterThan(tester.getSize(thumb('sku0')).height),
      );
      final arc = find.byKey(const ValueKey('product-arc'));
      final pages = tester.widget<PageView>(arc).controller!;
      expect(pages.page, 0);
      expect(
        tester.widget<PageView>(arc).childrenDelegate.estimatedChildCount,
        8,
      );
      await tester.drag(arc, const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(pages.page, 0);
      expect(tester.widget<ProductPage>(find.byType(ProductPage)).sku, 'sku3');
      pages.jumpToPage(7);
      await tester.pumpAndSettle();
      await tester.drag(arc, const Offset(-110, 0));
      await tester.pumpAndSettle();
      expect(pages.page, 7);
      expect(tester.widget<ProductPage>(find.byType(ProductPage)).sku, 'sku7');
      pages.jumpToPage(0);
      await tester.pumpAndSettle();
      await tester.drag(arc, const Offset(-82, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<ProductPage>(find.byType(ProductPage)).sku, 'sku0');
      await tester.drag(arc, const Offset(82, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<ProductPage>(find.byType(ProductPage)).sku, 'sku3');
      await tester.tap(find.byKey(const ValueKey('preview-sku1')));
      await tester.pumpAndSettle();
      expect(tester.widget<ProductPage>(find.byType(ProductPage)).sku, 'sku1');
      final photos = find.descendant(
        of: find.byType(ProductGallery),
        matching: find.byType(PageView),
      );
      await tester.drag(photos, const Offset(-310, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(photos).controller!.page, 1);
      await tester.drag(find.byType(ProductGallery), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(find.text('Swipe up for details'), findsNothing);
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        1,
      );
      expect(find.text('Product information'), findsOneWidget);
      await tester.drag(find.byType(ProductGallery), const Offset(0, 190));
      await tester.pumpAndSettle();
      expect(find.text('Swipe up for details'), findsOneWidget);
      await tester.tap(thumb('sku1'));
      await tester.pumpAndSettle();
      expect(find.text('Product information'), findsOneWidget);
      expect(
        tester.getRect(find.byType(ProductPage)),
        const Rect.fromLTWH(0, 0, 390, 800),
      );
      await tester.drag(find.byType(ProductGallery), const Offset(0, -395));
      await tester.pumpAndSettle();
      final shelf = find.byKey(const ValueKey('similar-products-carousel'));
      expect(shelf, findsOneWidget);
      final similar = find.descendant(of: shelf, matching: find.text('Tea 3'));
      await tester.ensureVisible(similar);
      await tester.pumpAndSettle();
      await tester.tap(similar);
      await tester.pumpAndSettle();
      expect(find.text('Swipe up for details'), findsOneWidget);
      expect(
        tester.widget<ProductPage>(find.byType(ProductPage).last).sku,
        'sku3',
      );
      await tester.tap(thumb('sku3'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(ProductPage).last),
        const Rect.fromLTWH(0, 0, 390, 800),
      );
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ProductPage), const Offset(0, 350));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(controller.offset, 200);
      expect(find.byType(ProductPage), findsNothing);
      await tester.tap(find.text('Tea 3'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ProductGallery), const Offset(0, 130));
      await tester.pumpAndSettle();
      expect(find.byType(ProductPage), findsNothing);
    },
  );
  for (final (compact, inCart) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    testWidgets(
      'Product sheet keeps quantity and filters declarations, compact $compact, in cart $inCart',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(compact ? 320 : 390, 820);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final store = SharedPreferencesStore(
          await SharedPreferences.getInstance(),
        );
        final commands = _Commands();
        final storeId = inCart ? 'store' : null;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              customerIdProvider.overrideWithValue(null),
              keyValueStoreProvider.overrideWithValue(store),
              shopProvider.overrideWithValue(_Shop()),
              resolvedDeliveryProvider.overrideWith(
                (ref) async => inCart ? delivery : null,
              ),
              if (inCart) cartCommandsProvider.overrideWithValue(commands),
              if (inCart)
                cartProvider.overrideWith(
                  (ref) async => (
                    id: 'basket',
                    revision: 1,
                    storeId: 'store',
                    addressId: 'address',
                    pendingOrderId: null,
                    lines: <CartLine>[
                      (
                        sku: 'tea',
                        quantity: commands.count,
                        available: 4,
                        advisoryPrice: 5000,
                        currentPrice: 5000,
                        hasThumbnail: false,
                        savedName: 'Tea',
                        savedCategory: null,
                        status: 'AVAILABLE',
                      ),
                    ],
                  ),
                ),
              catalogueCategoriesProvider(
                storeId,
              ).overrideWith((ref) async => []),
              mediaProvider(('store', 'v')).overrideWith((ref) async => []),
              for (final id in {null, storeId})
                productProvider((id, 'tea')).overrideWith(
                  (ref) async => (
                    id: 'tea',
                    version: 'v',
                    storeId: 'store',
                    name: 'Green tea',
                    brand: compact ? '' : 'Long Leaf Company',
                    categoryId: 'tea',
                    variant: null,
                    productType: 'STANDARD',
                    comboContents: const <String>[],
                    netQuantity: '100',
                    unit: 'g',
                    price: 5000,
                    mrp: 6000,
                    available: 4,
                    declarations: <String, Declaration>{
                      'ingredients': (state: 'CAPTURED', value: 'Tea leaves'),
                      'nutrition': (
                        state: 'NOT_DECLARED',
                        value: 'Hidden value',
                      ),
                    },
                  ),
                ),
            ],
            child: MaterialApp(
              theme: compact ? AppTheme.dark() : AppTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const ProductPage(store: 'store', sku: 'tea'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l = tester.element(find.byType(ProductPage)).l10n;
        final gallery = tester.getRect(find.byType(ProductGallery));
        expect(gallery.left, 0);
        expect(gallery.width, tester.view.physicalSize.width);
        expect(find.text('Long Leaf Company'), findsNothing);
        expect(
          tester.getTopLeft(find.text(l.productViewDetails)).dy,
          greaterThanOrEqualTo(820 * .40),
        );
        await tester.tap(find.text(l.productViewDetails));
        await tester.pumpAndSettle();
        expect(find.text(l.productHighlights), findsOneWidget);
        if (!compact) expect(find.text('Long Leaf Company'), findsWidgets);
        expect(find.text(l.redesignNutrition), findsNothing);
        await tester.tap(find.byTooltip(l.productIncrease).last);
        await tester.pumpAndSettle();
        if (inCart) {
          expect(commands.count, 3);
          ProviderScope.containerOf(
            tester.element(find.byType(ProductPage)),
            listen: false,
          ).invalidate(cartProvider);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text(l.redesignIngredients));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.redesignIngredients));
        await tester.pumpAndSettle();
        expect(find.text('Tea leaves'), findsOneWidget);
        expect(find.text(l.productUnknownAllergens), findsOneWidget);
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        expect(find.text(inCart ? '3' : '2'), findsOneWidget);
        if (inCart) {
          await tester.tap(find.byTooltip(l.productDecrease));
          await tester.pumpAndSettle();
          expect(commands.count, 2);
        }
      },
    );
  }
}

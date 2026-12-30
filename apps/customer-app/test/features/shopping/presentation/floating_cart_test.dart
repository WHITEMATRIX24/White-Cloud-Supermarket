import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/presentation/floating_cart.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/gen/app_localizations.dart';

void main() {
  testWidgets('Cart floats while shopping and follows the live basket', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(380, 720);
    addTearDown(tester.view.reset);
    var quantities = <int>[];
    var pending = false;
    var available = true;
    final container = ProviderContainer.test(
      overrides: [
        customerIdProvider.overrideWithValue('buyer'),
        cartProvider.overrideWith(
          (ref) async => decodeCart({
            'id': 'basket',
            'address_id': 'home',
            'store_id': 'shop',
            'revision': 1,
            if (pending) 'pending_order_id': 'order',
            'items': [
              for (final (i, quantity) in quantities.indexed)
                {
                  'sku_id': '$i',
                  'quantity': quantity,
                  'available': available ? 12 : 0,
                  'status': available ? 'AVAILABLE' : 'UNAVAILABLE',
                  'current_price_paise': available ? 2500 : null,
                  'advisory_price_paise': 2500,
                  'has_thumbnail': true,
                },
            ],
          }),
        ),
        for (var i = 0; i < 4; i++)
          cartThumbnailProvider((
            'basket',
            '$i',
          )).overrideWith((ref) async => null),
      ],
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ShopPage(
            title: 'Shop',
            floatingAction: FloatingCart(),
            child: SizedBox.expand(),
          ),
        ),
        GoRoute(
          path: '/cart',
          builder: (_, _) => const Scaffold(body: Text('Cart destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    Future<void> update(List<int> items) async {
      quantities = items;
      container.invalidate(cartProvider);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsNothing);
    await update([1]);
    expect(find.text('1 item · ₹25'), findsOneWidget);
    await update([1, 1, 1, 2]);
    expect(find.text('5 items · ₹125'), findsOneWidget);
    expect(find.byType(CircleAvatar), findsNWidgets(3));
    expect(tester.getCenter(find.byType(InkWell).last).dx, closeTo(190, 1));
    available = false;
    await update([2]);
    expect(find.text('2 items'), findsOneWidget);
    await update([]);
    expect(find.text('View cart'), findsNothing);
    pending = true;
    await update([1]);
    expect(find.text('View cart'), findsNothing);
    pending = false;
    available = true;
    tester.view.physicalSize = const Size(320, 600);
    await update([2, 3]);
    expect(find.byType(CircleAvatar), findsOneWidget);
    await tester.tap(find.text('View cart'));
    await tester.pumpAndSettle();
    expect(find.text('Cart destination'), findsOneWidget);
    expect(find.text('View cart'), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/account_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/address_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/checkout_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/order_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class _PreviewShop extends Fake implements ShopRepository {
  @override
  Future<Result<Cart?>> cart() async => const Result.ok(null);
  @override
  Future<Result<CustomerProfile>> profile() async =>
      Result.ok((name: null, phoneVerifiedAt: DateTime.utc(2026), revision: 1));
  @override
  Future<Result<ShopPageData<OrderSummary>>> orders({String? after}) async =>
      const Result.ok((items: <OrderSummary>[], next: null));
}

void main() {
  testWidgets('Customer account and empty views use the approved artwork', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final (page, name) in const [
        (AccountPage(), 'profile'),
        (CartPage(), 'cart'),
        (OrdersPage(), 'orders'),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              shopProvider.overrideWithValue(_PreviewShop()),
              customerIdProvider.overrideWithValue('sample'),
            ],
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: page,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.image(AssetImage('assets/redesign/cloud_$name.webp')),
          findsOneWidget,
        );
        if (page is OrdersPage) {
          expect(find.text('My orders').hitTestable(), findsOneWidget);
          for (final label in ['All', 'Active', 'Completed']) {
            expect(find.text(label).hitTestable(), findsOneWidget);
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
            expect(find.text('My orders').hitTestable(), findsOneWidget);
            expect(find.text('Your orders will appear here.'), findsOneWidget);
          }
          expect(find.text('Browse groceries').hitTestable(), findsOneWidget);
        }
        if (page is AccountPage) {
          expect(find.text('Inbox'), findsNothing);
          expect(find.text('Notification preferences'), findsNothing);
          expect(find.text('Preferences'), findsOneWidget);
          await tester.tap(find.text('Edit profile'));
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });

  testWidgets('Cloud artwork is bundled and scales to narrow layouts', (
    tester,
  ) async {
    for (final art in CloudArt.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 296,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      CloudBanner(art, const Text('White Cloud')),
                      CloudEmpty(art, 'White Cloud'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Address sections preserve input and reveal missing details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AddressEditorPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(6));
    await tester.enterText(find.byType(TextFormField).first, '682001');
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Recipient details');
    expect(find.byType(TextFormField), findsNWidgets(3));
    await tap('Delivery notes');
    expect(find.byType(TextFormField), findsNWidgets(2));
    await tap('Save address');
    expect(find.text('682001'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/app/app.dart';
import 'package:white_cloud_customer/app/router/app_router.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/widgets/brand_mark.dart';
import 'package:white_cloud_customer/features/auth/data/customer_session.dart';
import 'package:white_cloud_customer/features/auth/presentation/auth_controller.dart';

import 'support/customer_fixture.dart';
import 'support/shop_test_transport.dart';

Future<ProviderContainer> mount(
  WidgetTester tester,
  CustomerFixture fixture, {
  bool signedIn = false,
  TestSecureStore? secureStore,
  TestPreferences? preferencesStore,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 860);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = secureStore ?? TestSecureStore();
  final preferences = preferencesStore ?? TestPreferences();
  if (signedIn) {
    store.values['white-cloud.customer.session.$fixtureOrigin'] =
        '{"a":"access","r":"refresh"}';
    preferences.values['customer.onboarded'] = true;
  }
  final session = CustomerSession(
    CustomerApi(fixture.dio),
    store,
    Uri.parse(fixtureOrigin),
  );
  addTearDown(session.dispose);
  final container = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(fixture.dio),
      customerSessionProvider.overrideWithValue(session),
      keyValueStoreProvider.overrideWithValue(preferences),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const App()),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('retries an uncertain add as the same absolute quantity', (
    tester,
  ) async {
    final fixture = CustomerFixture()..loseCartResponse = true;
    final container = await mount(tester, fixture, signedIn: true);
    container.read(routerProvider).go('/products/$storeId/$skuId');
    await tester.pumpAndSettle();
    final add = find.text('Add to cart');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(fixture.quantity, 1);
    expect(find.textContaining('Connection unavailable'), findsOneWidget);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(fixture.quantity, 1);
    expect(find.text('Cart updated'), findsOneWidget);
  });

  testWidgets(
    'retains loaded catalogue on connection loss and refreshes after reconnect',
    (tester) async {
      final fixture = CustomerFixture();
      await mount(tester, fixture, signedIn: true);
      expect(find.text('Green tea'), findsOneWidget);
      fixture.catalogueOffline = true;
      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline. Showing products'), findsOneWidget);
      expect(find.text('Green tea'), findsOneWidget);
      expect(tester.takeException(), isNull);
      fixture.catalogueOffline = false;
      await tester.tap(find.byTooltip('Retry'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline. Showing products'), findsNothing);
      expect(find.text('Green tea'), findsOneWidget);
    },
  );

  testWidgets(
    'shopping and address selection fit a narrow display with large text',
    (tester) async {
      final container = await mount(tester, CustomerFixture(), signedIn: true);
      tester.view.physicalSize = const Size(360, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text('Shop groceries'), findsOneWidget);
      expect(tester.takeException(), isNull);
      container.read(routerProvider).go('/delivery');
      await tester.pumpAndSettle();
      expect(find.text('Saved addresses'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('official artwork, onboarding and guarded OTP navigation', (
    tester,
  ) async {
    final fixture = CustomerFixture();
    final container = await mount(tester, fixture);
    expect(find.byType(BrandMark), findsOneWidget);
    expect(find.text('Groceries delivered to you'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final otp = find.byKey(const ValueKey('otp'));
    expect(tester.widget<TextFormField>(otp).enabled, isFalse);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Continue as guest'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('phone')), '9812345678');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(otp).enabled, isTrue);
    await tester.enterText(otp, '123456');
    await tester.tap(find.text('Verify and sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Shop groceries'), findsOneWidget);
    expect(find.text('Home address'), findsOneWidget);
    container.read(routerProvider).go('/account');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phone')), findsOneWidget);
    container.read(routerProvider).go('/orders');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phone')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('searches the store catalogue and respects unknown allergens', (
    tester,
  ) async {
    await mount(tester, CustomerFixture(), signedIn: true);
    expect(find.text('Green tea'), findsOneWidget);
    expect(find.text('125.5 g'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('No matching products were found.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'GREEN');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Green tea'));
    await tester.pumpAndSettle();
    expect(find.textContaining('125.5 g'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Allergen information unavailable.'),
      220,
    );
    expect(find.text('Tea leaves'), findsOneWidget);
    expect(find.text('Allergen information unavailable.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'requires quote confirmation and never confirms payment from a hosted link',
    (tester) async {
      final fixture = CustomerFixture()
        ..createdCart = true
        ..quantity = 1;
      final container = await mount(tester, fixture, signedIn: true);
      container.read(routerProvider).go('/checkout');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get current quote'));
      await tester.pumpAndSettle();
      expect(fixture.placements, 0);
      expect(find.text('Total payable'), findsOneWidget);
      final place = find.text('Confirm and place order');
      await tester.scrollUntilVisible(place, 200);
      await tester.tap(place);
      await tester.pumpAndSettle();
      expect(fixture.placements, 1);
      expect(find.text('Waiting for verified payment'), findsOneWidget);
      await tester.tap(find.text('Open secure checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for verified payment'), findsOneWidget);
      expect(find.text('Order confirmed'), findsNothing);
      expect(fixture.paymentKeys, hasLength(1));
      fixture.failedPayment = true;
      await tester.tap(find.byTooltip('Refresh status').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Payment attempt failed.'), findsOneWidget);
      expect(find.textContaining('The local adapter'), findsNothing);
      final retryPayment = find.text('Start a new payment attempt');
      await tester.ensureVisible(retryPayment);
      await tester.tap(retryPayment);
      await tester.pumpAndSettle();
      expect(fixture.paymentKeys.toSet(), hasLength(2));
      expect(find.text('Waiting for verified payment'), findsOneWidget);
      fixture.expired = true;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.textContaining('The reservation expired.'), findsOneWidget);
      fixture.confirmed = true;
      await tester.tap(find.byTooltip('Refresh status').first);
      await tester.pumpAndSettle();
      expect(find.text('Order confirmed'), findsWidgets);
      final confirmedEvent = find.widgetWithText(ListTile, 'Order confirmed');
      await tester.scrollUntilVisible(confirmedEvent, 160);
      expect(confirmedEvent, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cold-start offline uses scoped store cache for catalogue and search, refreshes online, and clears on logout',
    (tester) async {
      final persistentSecure = TestSecureStore();
      final persistentPrefs = TestPreferences();
      final first = CustomerFixture();
      await mount(
        tester,
        first,
        signedIn: true,
        secureStore: persistentSecure,
        preferencesStore: persistentPrefs,
      );
      expect(find.text('Green tea'), findsOneWidget);

      // Restart with the same persisted stores while delivery estimate and catalogue are offline.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final restartedFixture = CustomerFixture()
        ..storeResolutionOffline = true
        ..catalogueOffline = true;
      final restarted = await mount(
        tester,
        restartedFixture,
        secureStore: persistentSecure,
        preferencesStore: persistentPrefs,
      );
      expect(find.textContaining('Offline. Showing products'), findsOneWidget);
      expect(find.text('Green tea'), findsOneWidget);
      expect(find.text('560001'), findsOneWidget);

      // Offline search filters cached products cleanly without network.
      await tester.enterText(find.byType(TextField), 'GREEN');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Green tea'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Reconnect and verify live refresh clears the offline banner and recovers address resolution.
      restartedFixture.storeResolutionOffline = false;
      restartedFixture.catalogueOffline = false;
      await tester.tap(find.byTooltip('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline. Showing products'), findsNothing);
      expect(find.text('Green tea'), findsOneWidget);
      expect(find.text('Home address'), findsOneWidget);

      // Sign out must evict the customer-scoped store and catalogue cache entries.
      restarted.read(routerProvider).go('/account');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('phone')), findsOneWidget);
      expect(
        await persistentPrefs.getString('white-cloud.catalogue.v1'),
        isNull,
      );
      expect(await persistentPrefs.getString('white-cloud.store.v1'), isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

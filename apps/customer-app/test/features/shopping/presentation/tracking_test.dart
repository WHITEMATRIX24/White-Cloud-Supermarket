import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/order_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

final _start = DateTime.utc(2026, 12, 28, 9);
final _window = (start: _start, end: _start.add(const Duration(hours: 2)));

OrderDetail _order(
  String status, {
  bool blocked = false,
  String id = 'id',
  List<OrderLine> lines = const [],
}) => (
  summary: (
    order: (
      id: id,
      reference: 'WC123',
      status: status,
      revision: 1,
      reservationDeadline: _start,
    ),
    channel: 'APP',
    createdAt: _start,
    window: _window,
    payable: 10000,
  ),
  address: (
    id: 'a',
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
      postalCode: '',
      landmark: null,
      instructions: null,
      latitude: null,
      longitude: null,
    ),
  ),
  history: [(status: 'CONFIRMED', at: _start)],
  lines: lines,
  safetyBlocked: blocked,
  deliveryFee: 0,
  totalTax: 0,
  merchandise: 10000,
);

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
  theme: AppTheme.dark(),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: child,
  ),
);

void main() {
  testWidgets(
    'order summary shows the recorded discount and repeat action in dark mode',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final delivered = _order(
        'DELIVERED',
        lines: [
          (
            name: 'Rice',
            skuId: 'rice',
            pack: null,
            quantity: 2,
            unitPrice: 5000,
            mrp: 6000,
            fulfilled: 2,
            cancelled: 0,
            tax: (cgst: 0, sgst: 0, igst: 0, cess: 0, gross: 10000),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            orderProvider('id').overrideWith((ref) async => delivered),
            resolvedDeliveryProvider.overrideWith((ref) async => null),
            paymentProvider('id').overrideWith(
              (ref) async => (
                status: 'REFUNDED',
                payable: 10000,
                offlineRefunded: 10000,
                attempts: <PaymentAttempt>[],
                refunds: <Refund>[],
                doorPayment: null,
              ),
            ),
          ],
          child: _app(const OrderPage('id')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Order summary'), findsOneWidget);
      expect(find.text('Product discount'), findsOneWidget);
      expect(find.text(compactMoney(-2000)), findsOneWidget);
      expect(find.text(compactMoney(12000)), findsNWidgets(2));
      expect(find.text('Repeat order').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -660));
      await tester.pumpAndSettle();
      expect(find.text('Refunds'), findsOneWidget);
      expect(find.text('Contact order support').hitTestable(), findsOneWidget);
      expect(find.text('Repeat order').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'search and confirmed history removal leave active orders and invoices available',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = await SharedPreferencesStore.create();
      final active = _order('PACKED', id: 'active');
      final delivered = _order(
        'DELIVERED',
        lines: [
          (
            name: 'Rice',
            skuId: null,
            pack: null,
            quantity: 1,
            unitPrice: 10000,
            mrp: 12000,
            fulfilled: 1,
            cancelled: 0,
            tax: (cgst: 0, sgst: 0, igst: 0, cess: 0, gross: 10000),
          ),
        ],
      );
      Widget page(String customer, {bool invoices = false}) => ProviderScope(
        key: UniqueKey(),
        overrides: [
          customerIdProvider.overrideWithValue(customer),
          keyValueStoreProvider.overrideWithValue(store),
          orderHistoryProvider.overrideWith(
            (ref) async => [delivered.summary, active.summary],
          ),
          orderProvider('id').overrideWith((ref) async => delivered),
          orderProvider('active').overrideWith((ref) async => active),
          resolvedDeliveryProvider.overrideWith((ref) async => null),
        ],
        child: _app(OrdersPage(invoices: invoices)),
      );
      await tester.pumpWidget(page('one'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'rice');
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      expect(find.text('Track order'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear completed history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear completed history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsNothing);
      expect(find.text('Track order'), findsOneWidget);
      await tester.pumpWidget(page('one'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsNothing);
      await tester.pumpWidget(page('one', invoices: true));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      await tester.pumpWidget(page('two'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsNothing);
    },
  );
  testWidgets('tracking refreshes packed orders then stops on cancellation', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          orderProvider('id').overrideWith(
            (ref) async => _order(++reads == 1 ? 'PACKED' : 'CANCELLED'),
          ),
          paymentProvider('id').overrideWith(
            (ref) async => (
              status: 'PAID',
              payable: 10000,
              offlineRefunded: 0,
              attempts: <PaymentAttempt>[],
              refunds: <Refund>[],
              doorPayment: null,
            ),
          ),
        ],
        child: _app(const OrderPage('id', showConfirmation: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.image(const AssetImage('assets/redesign/cloud_tray.webp')),
      findsOneWidget,
    );
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('Order cancelled'), findsWidgets);
    expect(find.text('Delivered'), findsNothing);
    expect(find.byType(CloudMoment), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'held and failed orders show no delivery promises or celebration',
    (tester) async {
      for (final status in [
        'PACKED',
        'CANCEL_REQUESTED',
        'DELIVERY_FAILED',
        'RETURN_RECEIVED',
        'CLOSED_FAILED',
      ]) {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SizedBox(
                width: 265,
                child: OrderTrackingBanner(
                  status: status,
                  blocked: status == 'PACKED',
                  reference: 'WC123',
                  window: _window,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CloudMoment), findsNothing);
        expect(find.textContaining('Delivery window'), findsNothing);
        if (status == 'PACKED') {
          expect(find.textContaining('on hold'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('cart and delivery feedback respect reduced motion', (
    tester,
  ) async {
    for (final reduced in [true, false]) {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SizedBox(
              width: 280,
              child: Column(
                children: [
                  const CartAddedMessage('Fruit Gift Hamper'),
                  OrderTrackingBanner(
                    status: 'DELIVERED',
                    blocked: false,
                    reference: 'WC123',
                    window: _window,
                  ),
                ],
              ),
            ),
          ),
          reduced: reduced,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fruit Gift Hamper'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.byType(LottieBuilder), findsNWidgets(reduced ? 0 : 2));
      expect(tester.takeException(), isNull);
    }
  });
}

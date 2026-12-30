import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';
import 'package:white_cloud_customer/features/shopping/presentation/saved_items.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

final _start = DateTime.utc(2026, 12, 28, 9);
final _window = (start: _start, end: _start.add(const Duration(hours: 2)));

OrderDetail _order(
  String status, {
  bool blocked = false,
  List<OrderLine> lines = const [],
}) => (
  summary: (
    order: (
      id: 'id',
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

void main() {
  test(
    'Buy again excludes cancelled, unfulfilled, held and duplicate items',
    () {
      OrderLine line(String id, {int? fulfilled, int? cancelled}) => (
        pack: null,
        name: id,
        skuId: id,
        mrp: null,
        fulfilled: fulfilled,
        cancelled: cancelled,
        quantity: 2,
        unitPrice: 100,
        tax: (cgst: 0, sgst: 0, igst: 0, cess: 0, gross: 200),
      );
      expect(
        purchasedItems([
          _order('PACKED', lines: [line('waiting')]),
          _order('CANCELLED', lines: [line('fruit')]),
          _order('DELIVERED', blocked: true, lines: [line('hold')]),
          _order(
            'DELIVERED',
            lines: [
              line('zero', fulfilled: 0),
              line('cancelled', cancelled: 2),
              line('tea', fulfilled: 1),
              line('milk'),
            ],
          ),
          _order('DELIVERED', lines: [line('tea')]),
        ]),
        {'tea': 'tea', 'milk': 'milk'},
      );
    },
  );

  test(
    'recent views preserve unique newest-first history and respect privacy',
    () {
      var value = const FeedInterests();
      for (var i = 0; i < 25; i++) {
        value = value.add(sku: '$i', viewedName: 'Item $i', weight: 15);
      }
      value = value
          .add(sku: '8', viewedName: 'Renamed', weight: 15)
          .add(sku: '9', weight: 20);
      final recent = FeedInterests.decode(value.encode()).recent;
      expect(recent.length, 20);
      expect(recent.keys.first, '8');
      expect(recent['8'], 'Renamed');
      expect(
        const FeedInterests(
          enabled: false,
        ).add(sku: '1', viewedName: 'One', weight: 15).recent,
        isEmpty,
      );
    },
  );

  late SharedPreferencesStore store;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = SharedPreferencesStore(await SharedPreferences.getInstance());
  });
  ProviderContainer containerFor(String id) {
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        customerIdProvider.overrideWithValue(id),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'saved items persist independently by account and support concurrent edits',
    () async {
      final first = containerFor('a');
      final provider = collectionsProvider('a');
      await first.read(provider.future);
      final actions = first.read(provider.notifier);
      expect(await actions.create('Weekly'), isTrue);
      final results = await Future.wait([
        actions.setItem('Weekly', '1', 'Milk', saved: true),
        actions.setItem('Weekly', '2', 'Tea', saved: true),
        actions.setItem(favouritesKey, '1', 'Milk', saved: true),
        actions.setItem(favouritesKey, '1', 'Milk', saved: true),
      ]);
      expect(results, everyElement(isTrue));
      final restored = await containerFor('a').read(provider.future);
      expect(restored['Weekly'], {'1': 'Milk', '2': 'Tea'});
      expect(restored[favouritesKey], {'1': 'Milk'});
      final second = containerFor('b');
      expect((await second.read(collectionsProvider('b').future)).keys, [
        favouritesKey,
      ]);
      expect(await second.read(provider.notifier).delete('Weekly'), isFalse);
      await actions.delete('Weekly');
      expect(first.read(provider).requireValue.keys, [favouritesKey]);
      await first.read(feedInterestsProvider.future);
      final interests = first.read(feedInterestsProvider.notifier);
      interests.record(sku: '1', viewedName: 'Milk', weight: 15);
      await interests.configure(enabled: true, clear: true);
      expect(
        (await containerFor('a').read(feedInterestsProvider.future)).recent,
        isEmpty,
      );
      expect(first.read(provider).requireValue[favouritesKey], {'1': 'Milk'});
    },
  );

  testWidgets('saved products use current names and stock and can be removed', (
    tester,
  ) async {
    await store.setString('shopping_lists_v1_a', '{"":{"tea":"Old tea"}}');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerIdProvider.overrideWithValue('a'),
          keyValueStoreProvider.overrideWithValue(store),
          resolvedDeliveryProvider.overrideWith((ref) async => null),
          productProvider((null, 'tea')).overrideWith(
            (ref) async => (
              id: 'tea',
              version: '1',
              storeId: null,
              name: 'Fresh tea',
              brand: 'Brand',
              categoryId: 'tea',
              variant: null,
              productType: 'STANDARD',
              comboContents: <String>[],
              netQuantity: '2',
              unit: 'pack',
              price: 2000,
              mrp: 3000,
              available: 0,
              declarations: <String, Declaration>{},
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SavedShoppingPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fresh tea'), findsOneWidget);
    expect(find.text('Old tea'), findsNothing);
    expect(find.text('Add to cart'), findsNothing);
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh tea'), findsNothing);
    await tester.tap(find.text('Shopping lists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New list'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Weekend');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Weekend (0)'), findsOneWidget);
  });
}

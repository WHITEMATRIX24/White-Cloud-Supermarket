import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/catalogue_pages.dart';
import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

Product item(
  String id, {
  String category = 'produce',
  String store = 'store',
  int stock = 3,
}) => (
  id: id,
  version: id,
  storeId: store,
  name: id,
  brand: 'Brand',
  categoryId: category,
  variant: null,
  productType: 'STANDARD',
  comboContents: const [],
  netQuantity: '1',
  unit: 'kg',
  price: 100,
  mrp: 100,
  available: stock,
  declarations: <String, Declaration>{},
);

ProductCategory category(String id, [String? parent]) => (
  id: id,
  name: id,
  parentId: parent,
  imageUrl: null,
  iconKey: null,
  displayOrder: null,
);
void main() {
  const saved = {
    '': {'milk': 'Milk', 'x': 'X'},
    'weekly': {'tea': 'Tea', 'milk': 'Milk'},
  };
  test(
    'explicit preferences survive a restart and ranking respects opt out',
    () {
      final profile = FeedInterests.decode(
        const FeedInterests(preferred: {'coffee'}, hidden: {'x'}).encode(),
      );
      final ranking = personalisedRanking(profile, saved, {'milk': 2});
      expect(ranking.skus, {'milk': 180, 'tea': 45});
      expect(ranking.categories, {'coffee': 55});
      final off = personalisedRanking(
        const FeedInterests(enabled: false),
        saved,
        {'milk': 2},
      );
      expect(off.skus, isEmpty);
      expect(off.categories, isEmpty);
      expect(off.purchased, isEmpty);
      expect(
        categoryBranch([
          category('fruit', 'food'),
          category('food'),
          category('apples', 'fruit'),
          category('other'),
        ], 'food'),
        {'food', 'fruit', 'apples'},
      );
    },
  );

  test('only available store matches with real reasons are suggested', () {
    final items = [
      item('milk', category: 'dairy'),
      item('tea'),
      item('x'),
      item('milk'),
      item('out', stock: 0),
      item('away', store: 'elsewhere'),
      item('cart'),
      item('unknown', category: 'other'),
      item('viewed', category: 'care'),
    ];
    final picks = shoppingPicks(
      products: items,
      profile: const FeedInterests(
        hidden: {'x'},
        preferred: {'produce'},
        recent: {'viewed': 'Viewed'},
      ),
      saved: saved,
      purchased: {'milk', 'away', 'cart', 'out'},
      inCart: {'cart'},
      store: 'store',
    );
    expect(picks.map((p) => p.product.id), ['milk', 'tea', 'viewed']);
    expect(picks.map((p) => p.reason), [
      PickReason.favourite,
      PickReason.shoppingList,
      PickReason.recent,
    ]);
    expect(
      shoppingPicks(
        products: items,
        profile: const FeedInterests(enabled: false),
        saved: saved,
        purchased: {'milk'},
        inCart: {},
        store: 'store',
      ),
      isEmpty,
    );
  });

  test('variety, stable order and six picks maximum', () {
    final picks = shoppingPicks(
      products: [
        for (var i = 0; i < 8; i++) item('$i'),
        item('milk', category: 'dairy'),
      ],
      profile: const FeedInterests(categories: {'produce': 10}),
      saved: {},
      purchased: {'milk'},
      inCart: {},
      store: 'store',
    );
    expect(picks.length, 6);
    expect(picks.first.reason, PickReason.purchased);
    expect(picks.last.product.id, '4');
    final varied = shoppingPicks(
      products: [
        item('one'),
        item('two'),
        item('milk', category: 'dairy'),
      ],
      profile: const FeedInterests(categories: {'produce': 15, 'dairy': 2}),
      saved: {},
      purchased: {},
      inCart: {},
      store: 'store',
    );
    expect(varied.map((p) => p.product.id), ['one', 'milk', 'two']);
  });

  testWidgets('recommendations align three complete cards after a swipe', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      FeedInterestsController.storageKey('buyer'): const FeedInterests(
        preferred: {'produce'},
      ).encode(),
    });
    final prefs = SharedPreferencesStore(await SharedPreferences.getInstance());
    final products = [
      'Apples',
      'Oranges',
      'Pears',
      'Bananas',
    ].map((name) => item(name)).toList();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerIdProvider.overrideWithValue('buyer'),
          keyValueStoreProvider.overrideWithValue(prefs),
          feedRankingProvider(
            'store',
          ).overrideWith((ref) async => const FeedRanking({}, {})),
          cartProvider.overrideWith((ref) async => null),
          resolvedDeliveryProvider.overrideWith((ref) async => null),
          for (final p in products)
            mediaProvider((
              'store',
              p.version,
            )).overrideWith((ref) async => <ProductMedia>[]),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: PersonalisedPicks(
                store: 'store',
                products: products,
                categories: [category('produce')],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Rect card(String id) => tester.getRect(find.byKey(ValueKey(id)));
    final left = card('Apples');
    final right = card('Pears');
    expect(left.left, 0);
    expect(right.right, 360);
    expect(left.height, right.height);
    await tester.dragFrom(left.center, const Offset(-252, 0));
    await tester.pumpAndSettle();
    expect(card('Bananas').left, closeTo(left.left, .01));
    expect(card('Bananas').width, closeTo(left.width, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('choose, hide, restore, then disable personalised picks', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = SharedPreferencesStore(await SharedPreferences.getInstance());
    final container = ProviderContainer(
      overrides: [
        customerIdProvider.overrideWithValue('buyer'),
        keyValueStoreProvider.overrideWithValue(prefs),
        feedRankingProvider(
          'store',
        ).overrideWith((ref) async => const FeedRanking({}, {})),
        cartProvider.overrideWith((ref) async => null),
        resolvedDeliveryProvider.overrideWith((ref) async => null),
        mediaProvider((
          'store',
          'Apples',
        )).overrideWith((ref) async => <ProductMedia>[]),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: PersonalisedPicks(
                store: 'store',
                products: [item('Apples')],
                categories: [category('produce')],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Tune picks'));
    await tester.pumpAndSettle();
    await tap('produce');
    await tap('Save');
    expect(find.text('A category you chose'), findsOneWidget);
    expect(find.text('Apples'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide this suggestion'));
    await tester.pumpAndSettle();
    expect(find.text('Apples'), findsNothing);
    await tester.tap(find.byTooltip('Tune picks'));
    await tester.pumpAndSettle();
    await tap('Restore hidden suggestions');
    await tap('Save');
    expect(find.text('Apples'), findsOneWidget);
    await container
        .read(feedInterestsProvider.notifier)
        .configure(enabled: false);
    await tester.pumpAndSettle();
    expect(find.text('Recommended for you'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

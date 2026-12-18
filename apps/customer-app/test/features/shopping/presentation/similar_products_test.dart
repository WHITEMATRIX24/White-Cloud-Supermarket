import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/utils/read_scope.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_repository.dart';
import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';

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

class _SimilarShop implements ShopRepository {
  final requests = <(String?, String?, String?)>[];
  @override
  Future<Result<ShopPageData<Product>>> catalogue(
    String? store, {
    String? after,
    String? search,
    String? category,
    ReadScope? scope,
  }) async {
    requests.add((store, category, after));
    return Result.ok(
      after == null
          ? (
              items: [
                item('current'),
                item('unavailable', stock: 0),
                item('wrong-category', category: 'dairy'),
                item('wrong-store', store: 'other'),
                item('first'),
              ],
              next: 'next',
            )
          : (items: [item('first'), item('second')], next: null),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Same category takes precedence over any personal score', () {
    const personal = FeedRanking({'fav': 2000}, {'dairy': 2000, 'produce': 40});
    final ranking = similarRanking(personal, 'produce');
    expect(ranking.categories['produce'], 1000);
    expect(ranking.categories['dairy'], 100);
    expect(ranking.skus['fav'], 200);
  });

  test(
    'Horizontal pages exclude current SKU, unavailable, wrong-store and duplicates, but include broader suggestions',
    () async {
      final shop = _SimilarShop();
      final session = SimilarFeedSession((
        store: 'store',
        category: 'produce',
        sku: 'current',
      ), similarRanking(const FeedRanking({}, {}), 'produce'));
      expect(session.hasMore, isTrue);
      await session.load(shop, ReadScope());
      expect(session.products.map((p) => p.id), ['wrong-category', 'first']);
      expect(session.hasMore, isTrue);
      await session.load(shop, ReadScope());
      expect(session.products.map((p) => p.id), [
        'wrong-category',
        'first',
        'second',
      ]);
      expect(session.hasMore, isFalse);
      expect(shop.requests, [('store', null, null), ('store', null, 'next')]);
    },
  );
}

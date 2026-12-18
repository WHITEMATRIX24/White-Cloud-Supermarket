import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/presentation/feed_preferences.dart';

void main() {
  test(
    'Interests give purchases/cart/search signals stronger priority and preserve previous snapshot',
    () {
      final first = const FeedInterests().add(
        sku: 'milk',
        category: 'dairy',
        weight: 15,
      );
      final next = first
          .add(sku: 'milk', category: 'dairy', weight: 20)
          .add(category: 'produce', weight: 10);
      expect(first.skus['milk'], 15);
      expect(next.skus['milk'], 35);
      expect(next.categories['dairy'], 12);
      expect(next.categories['produce'], 10);
      final restored = FeedInterests.decode(next.encode());
      expect(restored.skus, next.skus);
      expect(restored.categories, next.categories);
    },
  );
  test('Disabled and expired browsing preferences do not rank products', () {
    const off = FeedInterests(enabled: false);
    expect(off.add(sku: 'milk', weight: 20).skus, isEmpty);
    expect(FeedInterests.decode(off.encode()).enabled, isFalse);
    final expired = FeedInterests(
      skus: {'milk': 100},
      updated: DateTime.now().subtract(const Duration(days: 31)),
    );
    expect(FeedInterests.decode(expired.encode()).skus, isEmpty);
  });
  test('Score maps stay bounded', () {
    final scores = FeedInterests.bounded({
      for (var i = 0; i < 100; i++) '$i': 3000 + i,
    });
    expect(scores.length, 64);
    expect(scores.values.every((v) => v <= 2000), isTrue);
  });
}

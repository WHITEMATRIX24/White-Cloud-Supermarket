import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/domain/related_products.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

Product item(
  String id,
  String name, {
  String brand = 'Leaf',
  String store = 's',
  int stock = 4,
  int price = 10000,
  String size = '100',
}) => (
  id: id,
  version: id,
  storeId: store,
  name: name,
  brand: brand,
  categoryId: 'personal-care',
  variant: null,
  productType: 'STANDARD',
  comboContents: const [],
  netQuantity: size,
  unit: 'ml',
  price: price,
  mrp: price,
  available: stock,
  declarations: const {},
);
void main() {
  final original = item('base', 'Leaf Neem Face Wash 100 ml');
  test('sizes, substitutes and complements precede weaker matches', () {
    final candidates = [
      item('cream', 'Face Cream', brand: 'B'),
      item('wash', 'Daily Face Wash', brand: 'B', price: 9900),
      item('premium', 'Daily Face Wash', brand: 'C', price: 20000),
      item('scrub', 'Leaf Face Scrub'),
      item('large', 'Leaf Neem Face Wash 200ml', size: '200', price: 18000),
      item('favorite', 'Foaming Face Wash', brand: 'D', price: 11000),
    ];
    final result = relatedProducts(
      original,
      candidates,
      's',
      preferences: {'favorite': 45, 'cream': 100},
    );
    expect(result.map((p) => p.id), [
      'base',
      'large',
      'favorite',
      'wash',
      'premium',
      'scrub',
      'cream',
    ]);
    expect(relatedProducts(original, candidates, 's')[2].id, 'wash');
  });
  test(
    'no filler, cross-store, hidden, duplicate or unavailable suggestions',
    () {
      expect(
        relatedProducts(
          original,
          [
            original,
            item('other', 'Leaf Toothpaste'),
            item('soap', 'Hand Wash'),
            item('sold', 'Face wash', stock: 0),
            item('away', 'Face Wash', store: 'elsewhere'),
            item('hidden', 'Face Wash'),
            item('foot', 'Foot Care Cream'),
          ],
          's',
          hidden: {'hidden'},
          preferences: {'other': 100},
        ),
        [original],
      );
      final match = item('another', 'Facewash');
      expect(relatedProducts(original, [match, match], 's'), [original, match]);
    },
  );
  test(
    'unrecognized names only match identical products, never a broad category',
    () {
      final a = item('a', 'Unusual product');
      expect(relatedProducts(a, [item('b', 'Other product')], 's'), [a]);
    },
  );
}

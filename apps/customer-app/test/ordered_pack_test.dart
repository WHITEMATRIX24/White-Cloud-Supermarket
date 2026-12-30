import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

void main() {
  test('Two sets count as two products, retaining each returnable line', () {
    final lines = decodeShoppingLines({
      'packs': [
        {'sku_id': 'p', 'name': 'Weekend', 'quantity': 2},
      ],
      'items': [
        for (final sku in ['tea', 'coffee', 'loose'])
          {
            'sku_id': sku,
            'name': sku,
            'quantity': 4,
            'unit_price_paise': 100,
            if (sku == 'loose') 'mrp_paise': 125,
            if (sku != 'loose') 'combo_sku_id': 'p',
            'tax': {
              'cgst_paise': 0,
              'sgst_paise': 0,
              'igst_paise': 0,
              'cess_paise': 0,
              'gross_paise': 400,
            },
          },
      ],
    }, 'items');
    expect(lines.length, 3);
    expect(lines.first.mrp, isNull);
    expect(lines.last.mrp, 125);
    expect(lines.shoppingLines, [
      (name: 'Weekend', quantity: 2, gross: 800),
      (name: 'loose', quantity: 4, gross: 400),
    ]);
  });
}

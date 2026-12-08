import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/fiscal_document.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'preserves non-Latin names and descriptions in rendered text blocks',
    () async {
      final Invoice base = (
        number: 'WC-TEST-1',
        issuedAt: DateTime.utc(2026, 1, 2),
        total: 5200,
        seller: 'White Cloud',
        gstin: 'TEST',
        billingAddress: 'Synthetic billing address',
        deliveryAddress: 'Synthetic shipping address',
        recipient: 'Fixture customer',
        placeOfSupply: 'Karnataka',
        deliveryCharge: 200,
        deliveryTax: (cgst: 0, sgst: 0, igst: 0, cess: 0, gross: 200),
        lines: [
          (
            name: 'Rice',
            quantity: 1,
            gross: 5000,
            tax: (cgst: 0, sgst: 0, igst: 0, cess: 0, gross: 5000),
          ),
        ],
      );
      final Invoice multilingual = (
        number: base.number,
        issuedAt: base.issuedAt,
        total: base.total,
        seller: base.seller,
        gstin: base.gstin,
        billingAddress: base.billingAddress,
        deliveryAddress: base.deliveryAddress,
        recipient: 'ಪರೀಕ್ಷಾ ಗ್ರಾಹಕ',
        placeOfSupply: base.placeOfSupply,
        deliveryCharge: base.deliveryCharge,
        deliveryTax: base.deliveryTax,
        lines: [
          (name: 'चावल', quantity: 1, gross: 5000, tax: base.lines.single.tax),
        ],
      );
      final original = latin1.decode(await fiscalPdf(base));
      final rendered = latin1.decode(await fiscalPdf(multilingual));
      final image = RegExp(r'/Subtype\s*/Image\b');
      expect(rendered, startsWith('%PDF'));
      expect(
        image.allMatches(rendered).length,
        greaterThan(image.allMatches(original).length),
      );
    },
  );
}

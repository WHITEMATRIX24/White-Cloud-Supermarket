import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/fiscal_document.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('both themes use the bundled customer fonts', () async {
    for (final (name, folder, weights) in const [
      (CustomerType.body, 'dmsans', [400, 500, 600, 700, 800]),
      (CustomerType.heading, 'plusjakartasans', [700, 800]),
    ]) {
      final loader = FontLoader(name);
      for (final weight in weights) {
        loader.addFont(rootBundle.load('assets/fonts/$folder/$weight.ttf'));
      }
      await loader.load();
      expect(
        await rootBundle.loadString('assets/fonts/$folder/OFL.txt'),
        contains('SIL OPEN FONT LICENSE'),
      );
    }
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      expect(theme.textTheme.titleLarge?.fontFamily, CustomerType.heading);
      expect(theme.textTheme.bodyMedium?.fontFamily, CustomerType.body);
      expect(theme.textTheme.titleMedium?.fontWeight, FontWeight.w600);
      expect(theme.textTheme.labelLarge?.fontFamily, CustomerType.heading);
    }
    expect(compactMoney(19900), contains('\u20b9'));
    double measure(String value) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: CustomerType.price.copyWith(fontSize: 24),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    expect(measure('1111'), closeTo(measure('8888'), 0.1));
  });

  testWidgets('bilingual totals fit a phone with large text', (tester) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: SizedBox(
                width: 280,
                child: Column(
                  children: [
                    AmountRow('Art\u00edculos', 125050),
                    AmountRow('Total payable', 125050, strong: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  test('invoice embeds the local DM Sans fonts', () async {
    const tax = (gross: 0, igst: 0, cgst: 0, sgst: 0, cess: 0);
    final bytes = await fiscalPdf((
      number: 'WC-1',
      issuedAt: DateTime.utc(2026),
      total: 0,
      seller: 'White Cloud',
      gstin: 'sample',
      billingAddress: 'Store',
      deliveryAddress: 'Home',
      recipient: 'Customer',
      placeOfSupply: 'City',
      deliveryCharge: 0,
      deliveryTax: tax,
      lines: <InvoiceLine>[(name: 'Tea', quantity: 1, gross: 0, tax: tax)],
    ));
    final pdf = latin1.decode(bytes);
    expect(pdf, startsWith('%PDF-'));
    expect(pdf, contains('/FontFile2'));
    expect(pdf, contains('DMSans'));
  });
}

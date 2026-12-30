import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/data/shop_decode.dart';
import 'package:white_cloud_customer/features/shopping/presentation/account_pages.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

void main() {
  testWidgets('choose an issue directly and keep the customer message', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SupportFormPage(orderId: 'order'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(8));
    await tester.enterText(find.byType(TextFormField), 'A bottle is leaking');
    final damaged = find.byType(ChoiceChip).at(2);
    await tester.ensureVisible(damaged);
    await tester.tap(damaged);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(damaged).selected, isTrue);
    expect(find.text('A bottle is leaking'), findsOneWidget);
  });

  test('case list and conversation decode optional refund details', () {
    final row = {
      'id': 'case',
      'order_id': 'order',
      'category': 'REFUND',
      'state': 'RESOLUTION_PROPOSED',
    };
    expect(decodeSupport(row).refundAmount, isNull);
    final detail = decodeSupport({
      ...row,
      'refund_amount_paise': 14700,
      'refund_status': 'PAYOUT_REQUIRED',
      'order_reference': 'WC-25',
    });
    expect(detail.refundAmount, 14700);
    expect(detail.refundStatus, 'PAYOUT_REQUIRED');
    expect(detail.orderReference, 'WC-25');
  });
}

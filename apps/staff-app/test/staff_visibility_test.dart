import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/staff_design.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receipt_form.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_selector.dart';
import 'package:white_cloud_staff/l10n/gen/app_localizations.dart';

double contrast(Color front, Color back) {
  final a = Color.alphaBlend(front, back).computeLuminance();
  final b = back.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

class _CategoryRepo extends Fake implements ReceivingRepository {
  @override
  Future<Result<List<ReceivingChoice>>> suggestCategories(
    String productName,
  ) async => const Result.ok([
    (id: '1', label: 'Office supplies', detail: ''),
    (id: '2', label: 'Household essentials', detail: ''),
    (id: '3', label: 'Adhesives', detail: ''),
  ]);
}

void main() {
  for (final bins in [false, true]) {
    testWidgets('Picker results remain reachable with keyboard, bins=$bins', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 640),
              textScaler: TextScaler.linear(bins ? 1 : 1.5),
              viewInsets: const EdgeInsets.only(bottom: 290),
            ),
            child: ReceivingSelector(
              title: bins ? 'Bin reference' : 'Product category',
              categoryRepository: bins ? null : _CategoryRepo(),
              binCards: bins,
              search: (_) async => const Result.ok([
                (id: '4', label: 'Test result', detail: 'Details'),
              ]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (!bins) expect(find.text('Adhesives'), findsOneWidget);
      await tester.ensureVisible(find.text('Test result'));
      await tester.pumpAndSettle();
      expect(find.text('Test result').hitTestable(), findsOneWidget);
    });
  }
  test('Secondary controls have a readable foreground', () {
    final scheme = AppTheme.light().colorScheme;
    expect(
      contrast(scheme.onSecondary, scheme.secondary),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('Loading indicator stays visible on a busy button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: StaffPrimaryButton(
            label: 'Submit',
            onPressed: null,
            isLoading: true,
          ),
        ),
      ),
    );
    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(
      contrast(spinner.color!, StaffColors.border),
      greaterThanOrEqualTo(3),
    );
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('Narrow screen with enlarged text in $locale', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = await AppLocalizations.delegate.load(locale);
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    StaffScannerCard(
                      topLabel: s.staffScanProductBarcode,
                      bottomLabel: s.staffCenterCodeHint,
                      onTap: () {},
                    ),
                    StaffScannerCard(
                      topLabel: s.staffScanBag,
                      bottomLabel: s.staffBagsLeft(12),
                      onTap: () {},
                    ),
                    StaffPrimaryButton(
                      label: s.receiverVerifyConfirmMatch,
                      onPressed: () {},
                    ),
                    StaffNoticeBanner(
                      icon: Icons.info,
                      title: s.staffAwaitManager,
                      body: s.staffDeliveryDelayBody,
                      tone: StaffNoticeTone.success,
                    ),
                    ReceivingQuantityInput(
                      controller: controller,
                      label: 'Received units',
                      enabled: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final notice = tester.widget<RichText>(
        find.descendant(
          of: find.text(s.staffDeliveryDelayBody),
          matching: find.byType(RichText),
        ),
      );
      expect(
        contrast(notice.text.style!.color!, StaffColors.mint),
        greaterThanOrEqualTo(4.5),
      );
      expect(s.staffPrintedMrp, contains('₹'));
      expect(s.supplierSending, endsWith('…'));
      await tester.ensureVisible(find.text('24'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('24'));
      await tester.pump();
      expect(controller.text, '24');
    });
  }
}

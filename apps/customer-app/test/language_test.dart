import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_customer/core/providers/core_providers.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/features/auth/presentation/login_page.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';
import 'package:white_cloud_customer/l10n/language.dart';

void main() {
  test(
    'regional catalogue and status text preserves source data and brands',
    () async {
      const source = 'Aachi Tomato Pickle';
      final english = await AppLocalizations.delegate.load(const Locale('en'));
      expect(english.productLabel(source), source);
      expect(english.unitLabel('ml'), 'ml');
      for (final locale in AppLocalizations.supportedLocales) {
        if (locale.languageCode == 'en') continue;
        final s = await AppLocalizations.delegate.load(locale);
        expect(s.categoryLabel('Dairy & Bakery'), isNot('Dairy & Bakery'));
        expect(s.productLabel(source), 'Aachi ${s.itemTomatoPickle}');
        expect(
          s.photoLabel('$source (back)'),
          '${s.productLabel(source)} (${s.displayBack})',
        );
        expect(s.productLabel('New SKU 123'), 'New SKU 123');
        expect(
          s.productLabel('Closeup Toothpaste - 2 x 150 g'),
          contains('2 × 150'),
        );
        expect(s.statusLabel('REFUND_PENDING'), s.stateRefundPending);
        expect(s.statusLabel('MISSING_PRODUCT'), s.stateMissingProduct);
        expect(s.statusLabel('UPI'), 'UPI');
        expect(s.noticeLabel('ORDER_CONFIRMED'), s.noticeOrderConfirmed);
        expect(
          s.factLabel('Test Sample test'),
          s.displayTestDataOnlyUnverified,
        );
        expect(s.factLabel('Manufacturer Ltd'), 'Manufacturer Ltd');
      }
    },
  );

  test('each picker option has translations with working OTP values', () async {
    expect(
      AppLocalizations.supportedLocales.map((l) => l.languageCode),
      unorderedEquals(languageNames.keys),
    );
    expect(parseLanguage('unknown'), isNull);
    expect(AppLocalizations.supportedLocales.first, const Locale('en'));
    for (final code in languageNames.keys) {
      final strings = await AppLocalizations.delegate.load(Locale(code));
      expect(strings.verifyBody('4321'), contains('4321'));
      expect(strings.resendTimer(23), contains('23'));
      expect(strings.redesignItems(7), contains('7'));
      expect(strings.redesignProductCount(42), contains('42'));
      if (code != 'en') expect(strings.language, isNot('Language'));
    }
  });

  testWidgets('all language choices render on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(340, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final code in languageNames.keys) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale(code),
            home: const LoginPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final strings = await AppLocalizations.delegate.load(Locale(code));
      expect(find.text(strings.redesignMobile), findsOneWidget);
      expect(find.text(languageNames[code]!.$1), findsOneWidget);
      expect(tester.takeException(), isNull, reason: code);
    }
  });

  testWidgets('language changes on login without losing the typed number', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferencesStore.create();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [keyValueStoreProvider.overrideWithValue(store)],
        child: Consumer(
          builder: (context, ref, child) => MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: ref.watch(languageProvider),
            home: const LoginPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final phone = find.byKey(const ValueKey('phone'));
    final picker = find.byKey(const ValueKey('customer-language'));
    await tester.ensureVisible(phone);
    await tester.enterText(phone, '9876543210');
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-kn')));
    await tester.pumpAndSettle();
    expect(find.text('ಮೊಬೈಲ್ ಸಂಖ್ಯೆ'), findsOneWidget);
    expect(find.text('9876543210'), findsOneWidget);
    expect(
      parseLanguage(await store.getString(languageKey)),
      const Locale('kn'),
    );
  });
}

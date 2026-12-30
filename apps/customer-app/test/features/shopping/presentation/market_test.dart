import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

void main() {
  for (final language in ['en', 'es']) {
    testWidgets('Narrow checkout and cart headings scale in $language', (
      tester,
    ) async {
      for (final step in [1, 2, 3]) {
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: step == 2 ? AppTheme.dark() : AppTheme.light(),
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: SizedBox(
                  width: 280,
                  child: Builder(
                    builder: (context) => Column(
                      children: [
                        MarketHeading(
                          context.l10n.redesignMyCart,
                          LucideIcons.shoppingBag,
                          action: StatusPill(context.l10n.redesignItems(12)),
                        ),
                        CheckoutSteps(step: step),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(LucideIcons.check), findsNWidgets(step - 1));
        expect(find.byIcon(LucideIcons.wallet), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

void main() {
  test('mascot sparkles decode as a short local animation', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final composition = await AssetLottie(
      'assets/redesign/cloud_sparkles.json',
    ).load();
    expect(composition.layers, hasLength(4));
    expect(composition.duration.inMilliseconds, inInclusiveRange(290, 300));
  });

  for (final reduced in [true, false]) {
    testWidgets('loading and empty cart respect reduced motion = $reduced', (
      tester,
    ) async {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        Widget page(Widget child) => MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: child,
            ),
          ),
        );
        await tester.pumpWidget(
          page(
            SizedBox(
              height: 100,
              child: ShopAsync<int>(
                const AsyncLoading(),
                retry: () {},
                builder: (_) => const Text('Ready'),
              ),
            ),
          ),
        );
        final loader = find.byWidgetPredicate(
          (widget) => widget is Skeletonizer,
        );
        expect(loader, findsOneWidget);
        expect(
          tester.widget<Skeletonizer>(loader).effect,
          reduced ? isA<SolidColorEffect>() : isA<ShimmerEffect>(),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpWidget(page(const CloudEmpty(CloudArt.cart, 'Empty')));
        expect(find.byType(Image), findsOneWidget);
        expect(
          find.byType(LottieBuilder),
          reduced ? findsNothing : findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}

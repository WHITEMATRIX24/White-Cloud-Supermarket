import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/shopping/presentation/aurora_home.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

void main() {
  testWidgets('Aurora hero fits a small phone and invokes the real callback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var clicked = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            disableAnimations: true,
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: AuroraHero(
                  firstName: 'Sourav',
                  onPressed: () => clicked = true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hello, Sourav!'), findsOneWidget);
    await tester.tap(find.text('Start shopping'));
    await tester.pumpAndSettle();
    expect(clicked, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promotion artwork and action render at narrow width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var clicked = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AuroraPromo(
            title: 'Farm fresh picks',
            body: 'Explore fruits and vegetables.',
            art: 'harvest',
            colors: const [Colors.greenAccent, Colors.white],
            onTap: () => clicked = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shop now'));
    await tester.pumpAndSettle();
    expect(clicked, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('All nine home artwork assets are packaged', (tester) async {
    for (final name in [
      'produce',
      'dairy',
      'pantry',
      'snacks',
      'drinks',
      'personal',
      'home',
      'harvest',
      'breakfast',
    ]) {
      final asset = await rootBundle.load('assets/redesign/aurora-$name.webp');
      expect(asset.lengthInBytes, greaterThan(1000));
    }
  });
}

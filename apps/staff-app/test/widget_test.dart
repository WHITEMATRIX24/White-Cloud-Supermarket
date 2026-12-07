// Smoke test: the app boots to the login screen and, after signing in,
// lands on the tabbed home shell.
//
// See the `test/` subfolders for focused unit and widget tests of each layer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/app/app.dart';

void main() {
  testWidgets('boots to login, then signs in to the home shell', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: App()));
    await tester.pumpAndSettle();

    // Unauthenticated â†’ login screen.
    expect(find.text('Sign in'), findsOneWidget);
    final mark = find.byType(BrandMark);
    expect(tester.widget<BrandMark>(mark).variant, BrandMarkVariant.full);
    final logo = tester.widget<Image>(
      find.descendant(of: mark, matching: find.byType(Image)),
    );
    await tester.runAsync(
      () => precacheImage(
        logo.image,
        tester.element(mark),
        onError: (error, _) =>
            fail('Could not decode the official logo: $error'),
      ),
    );

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    // Authenticated â†’ tabbed shell with the home dashboard.
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Counter'), findsOneWidget);
    expect(tester.widget<BrandMark>(mark).variant, BrandMarkVariant.horizontal);
  });
}

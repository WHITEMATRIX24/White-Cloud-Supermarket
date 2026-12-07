import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/app/app.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';

import '../../support/staff_fixture.dart';

void main() {
  testWidgets(
    'MFA is entered on the branded sign-in screen and validated by the server',
    (tester) async {
      final auth = TestStaffAuth(requireMfa: true);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [staffAuthProvider.overrideWithValue(auth)],
          child: const App(),
        ),
      );
      await tester.pumpAndSettle();
      final user = find.widgetWithText(TextFormField, 'Staff username');
      final password = find.widgetWithText(TextFormField, 'Password');
      await tester.enterText(user, 'operator');
      await tester.enterText(password, 'fixture-only-password');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sign-in failed'), findsOneWidget);
      await tester.tap(find.text('Use an authenticator code'));
      await tester.pumpAndSettle();
      await tester.enterText(password, 'fixture-only-password');
      final code = find.widgetWithText(TextFormField, 'Authenticator code');
      await tester.ensureVisible(code);
      await tester.enterText(code, '123456');
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a workspace'), findsOneWidget);
      expect(find.text('Receiving'), findsOneWidget);
      expect(find.text('Store operations'), findsNothing);
    },
  );
}

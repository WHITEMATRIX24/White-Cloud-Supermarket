import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_brand/white_cloud_brand.dart';
import 'package:white_cloud_staff/app/app.dart';
import 'package:white_cloud_staff/app/router/app_router.dart';
import 'package:white_cloud_staff/core/providers/core_providers.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiver_panel.dart';

import 'support/recording_transport.dart';
import 'support/staff_fixture.dart';

void main() {
  testWidgets(
    'restored Staff session selects and switches server-issued workspaces',
    (tester) async {
      final auth = TestStaffAuth(signedIn: true);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            staffAuthProvider.overrideWithValue(auth),
            secureStoreProvider.overrideWithValue(MemorySecureStore()),
          ],
          child: const App(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose a workspace'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join(' / '),
      );
      final router = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      ).read(routerProvider);
      expect(
        find.byType(BrandMark),
        findsOneWidget,
        reason:
            '${router.routeInformationProvider.value.uri} ${router.routerDelegate.currentConfiguration.error} '
            '${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).join(" / ")}',
      );
      await tester.tap(find.text('Receiving'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiverPanel), findsOneWidget);
      expect(find.text(staffStoreA), findsOneWidget);
      await tester.tap(find.text('Change workspace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delivery'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiverPanel), findsNothing);
      expect(find.text(staffStoreB), findsOneWidget);
      expect(auth.identityReads, 2);
      expect(tester.takeException(), isNull);
    },
  );
}

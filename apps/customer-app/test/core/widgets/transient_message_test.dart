import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/core/widgets/app_snack_bar.dart';

void main() {
  testWidgets(
    'action messages expire and rapid updates replace queued messages',
    (tester) async {
      final key = GlobalKey<ScaffoldMessengerState>();
      await tester.pumpWidget(
        MaterialApp(scaffoldMessengerKey: key, home: const Scaffold()),
      );
      final messenger = key.currentState!;
      var taps = 0;
      void show(String name) => messenger.showTransientMessage(
        Text(name),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(label: 'Cart', onPressed: () => taps++),
      );
      show('First');
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      show('Second');
      show('Third');
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsNothing);
      expect(find.text('Third'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(taps, 0);
      show('Fourth');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cart'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(find.byType(SnackBar), findsNothing);
    },
  );
}

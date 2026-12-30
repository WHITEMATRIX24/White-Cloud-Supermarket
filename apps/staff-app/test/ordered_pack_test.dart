import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/features/operations/data/http_work.dart';
import 'package:white_cloud_staff/features/operations/presentation/task_panel.dart';

void main() {
  testWidgets('Staff pack the ordered sets and hand them over together', (
    tester,
  ) async {
    expect(decodePacks({}), isEmpty);
    final pack = decodePacks({
      'packs': [
        {
          'name': 'Weekend',
          'quantity': 2,
          'contents': ['2 × Tea', '1 × Coffee'],
        },
      ],
    }).single;
    for (final picking in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: PackInstructions(pack, picking: picking),
            ),
          ),
        ),
      );
      expect(find.text('2 × Weekend'), findsOneWidget);
      expect(
        find.textContaining(picking ? '2 × Tea' : 'Hand over'),
        findsOneWidget,
      );
    }
  });
}

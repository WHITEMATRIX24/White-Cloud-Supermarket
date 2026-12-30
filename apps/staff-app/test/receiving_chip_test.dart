import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';

void main() {
  testWidgets('Receiving options stay readable in a dialog', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AlertDialog(
            content: Wrap(
              children: [
                ChoiceChip(
                  label: const Text('10'),
                  selected: false,
                  onSelected: (_) {},
                ),
                ChoiceChip(
                  label: const Text('Capture printed declaration'),
                  selected: true,
                  onSelected: (_) {},
                ),
                ActionChip(label: const Text('Adhesives'), onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    for (final label in ['10', 'Capture printed declaration', 'Adhesives']) {
      final text = tester.widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      final background = label == 'Capture printed declaration'
          ? StaffColors.lavender
          : Colors.white;
      final color = text.text.style?.color;
      expect(color, isNotNull, reason: label);
      final foreground = Color.alphaBlend(color!, background);
      final contrast =
          (background.computeLuminance() + 0.05) /
          (foreground.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5), reason: label);
    }
  });
}

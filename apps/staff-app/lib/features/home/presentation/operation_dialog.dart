import 'package:flutter/material.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

typedef OperationField = ({
  String label,
  String Function(String)? error,
  bool numeric,
  bool secret,
  String? initial,
});

OperationField field(
  String label, {
  String? initial,
  bool numeric = false,
  bool secret = false,
  String Function(String)? error,
}) => (
  label: label,
  initial: initial,
  numeric: numeric,
  secret: secret,
  error: error,
);

Future<List<String>?> requestFields(
  BuildContext context,
  String title,
  List<OperationField> fields,
) => showDialog<List<String>>(
  context: context,
  builder: (_) => _OperationDialog(title, fields),
);

class _OperationDialog extends StatefulWidget {
  const _OperationDialog(this.title, this.fields);
  final String title;
  final List<OperationField> fields;

  @override
  State<_OperationDialog> createState() => _OperationDialogState();
}

class _OperationDialogState extends State<_OperationDialog> {
  final _form = GlobalKey<FormState>();
  late final _fields = widget.fields
      .map((entry) => TextEditingController(text: entry.initial))
      .toList(growable: false);

  @override
  void dispose() {
    for (final controller in _fields) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, entry) in widget.fields.indexed) ...[
            AppTextField(
              label: entry.label,
              controller: _fields[index],
              obscurable: entry.secret,
              keyboardType: entry.numeric
                  ? TextInputType.number
                  : TextInputType.text,
              validator: (value) {
                final input = value?.trim() ?? '';
                if (entry.error case final check?) {
                  final error = check(input);
                  return error.isEmpty ? null : error;
                }
                return input.isEmpty ? context.l10n.staffInvalidInput : null;
              },
            ),
            const Gap(AppSpacing.sm),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState?.validate() != true) return;
          Navigator.pop(
            context,
            _fields.map((controller) => controller.text.trim()).toList(),
          );
        },
        child: Text(context.l10n.staffConfirm),
      ),
    ],
  );
}

final _uuid = RegExp(r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

String Function(String) identifier(
  BuildContext context, {
  bool optional = false,
}) {
  final invalid = context.l10n.staffInvalidInput;
  return (value) =>
      _uuid.hasMatch(value) || optional && value.isEmpty ? '' : invalid;
}

String Function(String) units(
  BuildContext context, {
  int minimum = 1,
  int? maximum,
}) {
  final invalid = context.l10n.staffInvalidInput;
  return (value) {
    final count = int.tryParse(value);
    return count != null && count >= minimum && count <= (maximum ?? 2147483647)
        ? ''
        : invalid;
  };
}

String? optionalText(String text) => text.isEmpty ? null : text;

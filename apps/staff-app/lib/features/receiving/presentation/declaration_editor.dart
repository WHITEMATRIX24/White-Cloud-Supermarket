import 'package:flutter/material.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class DeclarationEditor extends StatefulWidget {
  const DeclarationEditor({
    super.key,
    required this.title,
    required this.field,
    required this.current,
  });
  final String title;
  final String field;
  final Object? current;

  @override
  State<DeclarationEditor> createState() => _DeclarationEditorState();
}

class _Nutrient {
  _Nutrient(Map<dynamic, dynamic> data)
    : name = TextEditingController(text: data['name']?.toString() ?? ''),
      value = TextEditingController(text: data['value']?.toString() ?? ''),
      unit = TextEditingController(text: data['unit']?.toString() ?? ''),
      rda = TextEditingController(text: data['percent_rda']?.toString() ?? '');
  final TextEditingController name, value, unit, rda;
  void dispose() {
    name.dispose();
    value.dispose();
    unit.dispose();
    rda.dispose();
  }
}

class _DeclarationEditorState extends State<DeclarationEditor> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  final _rows = <_Nutrient>[];
  String _state = 'CAPTURED';
  bool get _nutrition => widget.field == 'nutrition';
  bool get _list =>
      const {'ingredients', 'allergens', 'may_contain'}.contains(widget.field);

  @override
  void initState() {
    super.initState();
    final raw = widget.current;
    if (raw is Map) {
      final state = raw['state'];
      if (const {
        'CAPTURED',
        'NOT_DECLARED',
        'NOT_APPLICABLE',
        'UNCAPTURED',
      }.contains(state)) {
        _state = state as String;
      }
    }
    final value = raw is Map ? raw['value'] : raw;
    if (_nutrition) {
      if (value is List) {
        for (final r in value.whereType<Map<dynamic, dynamic>>()) {
          _rows.add(_Nutrient(r));
        }
      }
      if (_rows.isEmpty) _rows.add(_Nutrient({}));
    } else {
      _text.text = value is List ? value.join('\n') : value?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _text.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Object? value;
    if (_state == 'CAPTURED') {
      if (_nutrition) {
        value = [
          for (final r in _rows)
            {
              'name': r.name.text.trim(),
              'value': r.value.text.trim(),
              'unit': r.unit.text.trim(),
              if (r.rda.text.trim().isNotEmpty)
                'percent_rda': r.rda.text.trim(),
            },
        ];
      } else if (_list) {
        value = _text.text
            .split(RegExp(r'[\n;]'))
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList();
      } else {
        value = _text.text.trim();
      }
    }
    Navigator.of(
      context,
    ).pop<Map<String, Object?>>({'state': _state, 'value': ?value});
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool optional = false,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: (text) => !optional && (text ?? '').trim().isEmpty
          ? context.l10n.staffInvalidInput
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.receiverVerifyDeclarationHint),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (state, label) in [
                    ('CAPTURED', s.staffDeclared),
                    ('NOT_DECLARED', s.staffNotDeclared),
                    ('NOT_APPLICABLE', s.staffNotApplicable),
                    ('UNCAPTURED', s.staffUncaptured),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _state == state,
                      onSelected: (_) => setState(() => _state = state),
                    ),
                ],
              ),
              if (_state == 'CAPTURED') ...[
                const SizedBox(height: 12),
                if (_nutrition) ...[
                  for (final (index, row) in _rows.indexed)
                    Card(
                      key: ObjectKey(row),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${s.receiverVerifyNutrient} ${index + 1}',
                                  ),
                                ),
                                IconButton(
                                  tooltip: s.receiverVerifyRemoveNutrient,
                                  onPressed: _rows.length == 1
                                      ? null
                                      : () => setState(() {
                                          _rows.remove(row);
                                          row.dispose();
                                        }),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ],
                            ),
                            _field(row.name, s.receiverVerifyNutrient),
                            const SizedBox(height: 8),
                            _field(row.value, s.receiverVerifyNutrientValue),
                            const SizedBox(height: 8),
                            _field(row.unit, s.staffQuantityUnit),
                            const SizedBox(height: 8),
                            _field(
                              row.rda,
                              s.receiverVerifyRda,
                              optional: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: _rows.length >= 100
                        ? null
                        : () => setState(() => _rows.add(_Nutrient({}))),
                    icon: const Icon(Icons.add),
                    label: Text(s.receiverVerifyAddNutrient),
                  ),
                ] else
                  TextFormField(
                    controller: _text,
                    minLines: _list ? 4 : 2,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: widget.title,
                      helperText: _list ? s.receiverVerifyListHint : null,
                      helperMaxLines: 2,
                    ),
                    validator: (text) {
                      final value = (text ?? '').trim();
                      if (value.isEmpty ||
                          (_list &&
                              value
                                  .split(RegExp(r'[\n;]'))
                                  .every((v) => v.trim().isEmpty))) {
                        return s.staffInvalidInput;
                      }
                      return null;
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(s.staffConfirm)),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/home/presentation/operation_dialog.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/receiving_selector.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

int? _parseRupees(String raw) {
  final text = raw.trim();
  if (!RegExp(r'^\d{1,11}(?:\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final whole = int.tryParse(parts.first);
  if (whole == null) return null;
  final paise =
      whole * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  return paise <= 1000000000000 ? paise : null;
}

class ReceiptForm extends StatefulWidget {
  const ReceiptForm({
    required this.repository,
    required this.isAuthorized,
    this.version,
    this.supplier,
    this.purchaseReference,
    this.lockPurchaseReference = false,
    super.key,
  });

  final ReceivingRepository repository;
  final bool Function() isAuthorized;
  final ReceivingChoice? version;
  final ReceivingChoice? supplier;
  final String? purchaseReference;
  final bool lockPurchaseReference;

  @override
  State<ReceiptForm> createState() => _ReceiptFormState();
}

class _ReceiptFormState extends State<ReceiptForm> {
  final _form = GlobalKey<FormState>();
  final _batch = TextEditingController();
  final _quantity = TextEditingController();
  final _price = TextEditingController();
  late final _purchase = TextEditingController(text: widget.purchaseReference);
  final _manufactured = TextEditingController();
  final _expiry = TextEditingController();
  final _choices = <ReceivingOption, ReceivingChoice>{};
  bool _busy = false;
  bool _submitted = false;
  bool _retrySameReceipt = false;
  Failure? _failure;

  @override
  void initState() {
    super.initState();
    if (widget.version case final version?) {
      _choices[ReceivingOption.versions] = version;
    }
    if (widget.supplier case final supplier?) {
      _choices[ReceivingOption.suppliers] = supplier;
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _batch,
      _quantity,
      _price,
      _purchase,
      _manufactured,
      _expiry,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _choose(ReceivingOption kind, String label) async {
    if (!widget.isAuthorized()) return;
    final choice = await showDialog<ReceivingChoice>(
      context: context,
      builder: (_) => ReceivingSelector(
        title: label,
        search: (query) => widget.repository.choices(kind, query),
        emptyMessage: kind == ReceivingOption.suppliers
            ? context.l10n.staffNoSupplierMatch
            : null,
        supplierRepository: kind == ReceivingOption.suppliers
            ? widget.repository
            : null,
        binCards: kind == ReceivingOption.bins,
      ),
    );
    if (mounted && widget.isAuthorized() && choice != null) {
      setState(() => _choices[kind] = choice);
    }
  }

  Future<void> _post() async {
    if (_busy || !widget.isAuthorized()) return;
    setState(() => _submitted = true);
    if (!_form.currentState!.validate() || _choices.length != 3) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final result = await widget.repository.receive(
      supplier: _choices[ReceivingOption.suppliers]!.id,
      version: _choices[ReceivingOption.versions]!.id,
      bin: _choices[ReceivingOption.bins]!.id,
      batch: _batch.text.trim(),
      quantity: int.parse(_quantity.text.trim()),
      mrp: _parseRupees(_price.text)!,
      purchase: optionalText(_purchase.text.trim()),
      manufactured: optionalText(_manufactured.text.trim()),
      expires: optionalText(_expiry.text.trim()),
    );
    if (!mounted) return;
    final receipt = result.valueOrNull;
    if (receipt != null && widget.isAuthorized()) {
      Navigator.of(context).pop(receipt);
      return;
    }
    final failure = result.failureOrNull;
    setState(() {
      _busy = false;
      _failure = failure;
      _retrySameReceipt =
          failure is NetworkFailure ||
          failure is DataFailure ||
          failure is ServerFailure &&
              ((failure.statusCode ?? 500) >= 500 || failure.statusCode == 429);
    });
  }

  Future<void> _pickDate(TextEditingController controller) async {
    if (_busy || _retrySameReceipt || !widget.isAuthorized()) return;
    final first = DateTime(1900);
    final last = DateTime(2200, 12, 31);
    final current = DateTime.tryParse(controller.text);
    final date = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate:
          current != null && !current.isBefore(first) && !current.isAfter(last)
          ? current
          : DateTime.now(),
    );
    if (mounted && widget.isAuthorized() && date != null) {
      controller.text = date.toIso8601String().split('T').first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final editable = !_busy && !_retrySameReceipt;
    String? checkDate(String? raw) {
      final value = raw?.trim() ?? '';
      if (value.isEmpty) return null;
      final parsed = DateTime.tryParse(value);
      return value.length == 10 &&
              parsed?.toIso8601String().split('T').first == value
          ? null
          : s.staffInvalidInput;
    }

    String? Function(String?) count({int minimum = 1, required int maximum}) {
      final check = units(context, minimum: minimum, maximum: maximum);
      return (value) {
        final error = check(value?.trim() ?? '');
        return error.isEmpty ? null : error;
      };
    }

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(s.staffReceiveStock),
        content: SizedBox(
          width: 440,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (kind, label) in [
                  (ReceivingOption.versions, s.staffProductName),
                  (ReceivingOption.suppliers, s.staffSupplier),
                  (ReceivingOption.bins, s.staffBin),
                ]) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    subtitle: Text(
                      _choices[kind]?.label ?? s.staffChooseReceiptOption,
                    ),
                    trailing:
                        (kind == ReceivingOption.versions &&
                                widget.version != null) ||
                            (kind == ReceivingOption.suppliers &&
                                widget.supplier != null)
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap:
                        !editable ||
                            (kind == ReceivingOption.versions &&
                                widget.version != null) ||
                            (kind == ReceivingOption.suppliers &&
                                widget.supplier != null)
                        ? null
                        : () => _choose(kind, label),
                  ),
                  if (_submitted && _choices[kind] == null)
                    Text(
                      s.staffInvalidInput,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                AppTextField(
                  label: s.staffBatch,
                  controller: _batch,
                  enabled: editable,
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? s.staffInvalidInput
                      : null,
                ),
                const SizedBox(height: 10),
                ReceivingQuantityInput(
                  controller: _quantity,
                  enabled: editable,
                  label: s.receiver3Quantity,
                  validator: count(maximum: 1000000),
                ),
                const SizedBox(height: 10),
                AppTextField(
                  label: s.receiverMrpRupees,
                  controller: _price,
                  enabled: editable,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) => _parseRupees(value ?? '') == null
                      ? s.staffInvalidInput
                      : null,
                ),
                const SizedBox(height: 10),
                AppTextField(
                  label: s.staffPurchase,
                  controller: _purchase,
                  enabled: editable && !widget.lockPurchaseReference,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: s.staffManufactured,
                        controller: _manufactured,
                        enabled: editable,
                        validator: checkDate,
                      ),
                    ),
                    IconButton(
                      tooltip: s.staffManufactured,
                      onPressed: editable
                          ? () => _pickDate(_manufactured)
                          : null,
                      icon: const Icon(Icons.calendar_today_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: s.staffExpiry,
                        controller: _expiry,
                        enabled: editable,
                        validator: checkDate,
                      ),
                    ),
                    IconButton(
                      tooltip: s.staffExpiry,
                      onPressed: editable ? () => _pickDate(_expiry) : null,
                      icon: const Icon(Icons.calendar_today_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(s.staffReceiptBlocked),
                if (_failure case final failure?) ...[
                  const SizedBox(height: 8),
                  StaffNoticeBanner(
                    icon: Icons.error_outline,
                    title: _retrySameReceipt
                        ? s.staffRetryUncertain
                        : failure.localizedMessage(context),
                    tone: StaffNoticeTone.danger,
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: _busy ? null : _post,
            child: Text(_retrySameReceipt ? s.retry : s.staffReceipt),
          ),
        ],
      ),
    );
  }
}

class ReceivingQuantityInput extends StatelessWidget {
  const ReceivingQuantityInput({
    required this.controller,
    required this.label,
    required this.enabled,
    this.validator,
    this.maximum = 1000000,
    super.key,
  });
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final String? Function(String?)? validator;
  final int maximum;

  void _set(int value) {
    if (!enabled) return;
    controller.text = value.clamp(1, maximum).toString();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final current = int.tryParse(value.text);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: enabled && (current ?? 0) > 1
                        ? () => _set(current! - 1)
                        : null,
                    icon: const Icon(Icons.remove),
                    tooltip: '-1',
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: controller,
                      enabled: enabled,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      validator: validator,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: enabled && (current ?? 0) < maximum
                        ? () => _set((current ?? 0) + 1)
                        : null,
                    icon: const Icon(Icons.add),
                    tooltip: '+1',
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final count in const [6, 12, 24, 48])
                    if (count <= maximum)
                      ChoiceChip(
                        label: Text('$count'),
                        selected: current == count,
                        onSelected: enabled ? (_) => _set(count) : null,
                      ),
                ],
              ),
            ],
          );
        },
      );
}

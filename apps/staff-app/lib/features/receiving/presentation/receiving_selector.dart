import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/features/receiving/presentation/category_requests.dart';
import 'package:white_cloud_staff/features/receiving/presentation/supplier_requests.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class ReceivingSelector extends StatefulWidget {
  const ReceivingSelector({
    required this.title,
    required this.search,
    this.emptyMessage,
    this.supplierRepository,
    this.categoryRepository,
    this.productName,
    this.binCards = false,
    super.key,
  });

  final String title;
  final Future<Result<List<ReceivingChoice>>> Function(String) search;
  final String? emptyMessage;
  final ReceivingRepository? supplierRepository;
  final ReceivingRepository? categoryRepository;
  final String? productName;
  final bool binCards;

  @override
  State<ReceivingSelector> createState() => _ReceivingSelectorState();
}

class _ReceivingSelectorState extends State<ReceivingSelector> {
  final _search = TextEditingController();
  late var _results = widget.search('');
  late final _suggestions = widget.categoryRepository?.suggestCategories(
    widget.productName ?? '',
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _submit() {
    _debounce?.cancel();
    if (mounted) setState(() => _results = widget.search(_search.text.trim()));
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _submit);
  }

  Future<void> _newSupplier() async {
    final repo = widget.supplierRepository;
    if (repo == null) return;
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _SupplierRequestDialog(repo),
    );
    if (mounted && sent == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.supplierSent)));
      _submit();
    }
  }

  Future<void> _history() async {
    final repo = widget.supplierRepository;
    if (repo == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => SupplierHistoryDialog(load: repo.supplierRequests),
    );
    if (mounted) _submit();
  }

  Future<void> _newCategory() async {
    final repo = widget.categoryRepository;
    if (repo == null) return;
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => CategoryRequestDialog(repo),
    );
    if (mounted && sent == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Category request sent to Admin.')),
      );
      _submit();
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      height: 350,
      child: Column(
        children: [
          TextField(
            controller: _search,
            maxLength: 100,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submit(),
            onChanged: _changed,
            decoration: InputDecoration(
              labelText: context.l10n.staffSearchOptions,
              suffixIcon: IconButton(
                tooltip: context.l10n.staffSearchOptions,
                onPressed: _submit,
                icon: const Icon(Icons.search),
              ),
            ),
          ),
          if (widget.categoryRepository != null && _suggestions != null)
            FutureBuilder(
              future: _suggestions,
              builder: (context, snapshot) {
                final items =
                    snapshot.data?.valueOrNull ?? const <ReceivingChoice>[];
                if (items.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Suggested categories ? verify before selecting',
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final item in items.take(3))
                          ActionChip(
                            label: Text(item.label),
                            onPressed: () => Navigator.pop(context, item),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          const Gap(AppSpacing.sm),
          Expanded(
            child: FutureBuilder(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items =
                    snapshot.data?.valueOrNull ?? const <ReceivingChoice>[];
                final failure = snapshot.data?.failureOrNull;
                if (failure != null) {
                  return ErrorView(
                    message: failure.localizedMessage(context),
                    onRetry: _submit,
                  );
                }
                if (items.isEmpty) {
                  return EmptyView(
                    message: widget.emptyMessage ?? context.l10n.staffNoWork,
                  );
                }
                if (widget.binCards) {
                  return GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          mainAxisExtent: 108,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return OutlinedButton(
                        onPressed: () => Navigator.pop(context, item),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.inventory_2_outlined),
                            const SizedBox(height: 4),
                            Text(
                              item.label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (item.detail.isNotEmpty)
                              Text(
                                item.detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      );
                    },
                  );
                }
                return ListView(
                  children: [
                    for (final item in items)
                      ListTile(
                        title: Text(item.label),
                        subtitle: item.detail.isEmpty
                            ? null
                            : Text(item.detail),
                        onTap: () => Navigator.pop(context, item),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      if (widget.categoryRepository != null)
        TextButton.icon(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => CategoryRequestHistory(widget.categoryRepository!),
          ),
          icon: const Icon(Icons.history),
          label: const Text('My requests'),
        ),
      if (widget.categoryRepository != null)
        TextButton.icon(
          onPressed: _newCategory,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: const Text('Request category'),
        ),
      if (widget.supplierRepository != null)
        TextButton.icon(
          onPressed: _history,
          icon: const Icon(Icons.history),
          label: Text(context.l10n.supplierHistory),
        ),
      if (widget.supplierRepository != null)
        TextButton.icon(
          onPressed: _newSupplier,
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: Text(context.l10n.receiver3SupplierNeeded),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
    ],
  );
}

class _SupplierRequestDialog extends StatefulWidget {
  const _SupplierRequestDialog(this.repository);
  final ReceivingRepository repository;
  @override
  State<_SupplierRequestDialog> createState() => _SupplierRequestDialogState();
}

class _SupplierRequestDialogState extends State<_SupplierRequestDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _phone = TextEditingController(),
      _gst = TextEditingController(),
      _address = TextEditingController();
  XFile? _invoice;
  String? _evidence, _error;
  bool _busy = false;
  @override
  void dispose() {
    for (final c in [_name, _phone, _gst, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        imageQuality: 90,
      );
      if (photo == null || !mounted) return;
      setState(() {
        _invoice = photo;
        _evidence = null;
        _error = null;
      });
    } on Exception {
      if (mounted) setState(() => _error = context.l10n.supplierPhotoError);
    }
  }

  Future<void> _send() async {
    if (_busy || _invoice == null || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_evidence == null) {
        final photo = _invoice!;
        final size = await photo.length();
        if (size > 8 * 1024 * 1024 || size == 0) {
          if (mounted) setState(() => _error = context.l10n.supplierPhotoError);
          return;
        }
        final bytes = await photo.readAsBytes();
        final result = await widget.repository.upload(
          bytes,
          photo.name.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg',
          'INVOICE',
        );
        if (!mounted) return;
        if (!result.isOk) {
          setState(
            () => _error = result.failureOrNull!.localizedMessage(context),
          );
          return;
        }
        _evidence = result.valueOrNull;
      }
      final result = await widget.repository.requestSupplier({
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'gstin': _gst.text.trim().isEmpty
            ? null
            : _gst.text.trim().toUpperCase(),
        'address': _address.text.trim(),
        'invoice_evidence_id': _evidence,
      });
      if (!mounted) return;
      if (result.isOk) {
        Navigator.pop(context, true);
      } else {
        setState(
          () => _error = result.failureOrNull!.localizedMessage(context),
        );
      }
    } on Exception {
      if (mounted) setState(() => _error = context.l10n.supplierPhotoError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(s.supplierNew),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.supplierHint),
                const SizedBox(height: 12),
                for (final (controller, label, keyboard, max) in [
                  (_name, s.receiver3SupplierName, TextInputType.text, 200),
                  (_phone, s.receiver3SupplierPhone, TextInputType.phone, 40),
                  (_gst, s.receiver3SupplierGst, TextInputType.text, 15),
                  (
                    _address,
                    s.receiver3SupplierAddress,
                    TextInputType.streetAddress,
                    500,
                  ),
                ]) ...[
                  TextFormField(
                    controller: controller,
                    enabled: !_busy,
                    keyboardType: keyboard,
                    maxLength: max,
                    decoration: InputDecoration(
                      labelText: label,
                      counterText: '',
                    ),
                    validator: (value) {
                      final v = (value ?? '').trim();
                      if (controller == _gst) {
                        return v.isEmpty ||
                                RegExp(
                                  r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
                                ).hasMatch(v.toUpperCase())
                            ? null
                            : s.staffInvalidInput;
                      }
                      if (controller == _phone) {
                        return RegExp(r'^[+0-9 ()-]{7,40}$').hasMatch(v)
                            ? null
                            : s.staffInvalidInput;
                      }
                      return v.length < (controller == _address ? 5 : 2)
                          ? s.staffInvalidInput
                          : null;
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  s.supplierInvoice,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (_invoice != null)
                  ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(_invoice!.name),
                    subtitle: Text(s.supplierAttached),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(s.supplierCamera),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(s.supplierGallery),
                    ),
                  ],
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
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
            onPressed: _busy || _invoice == null ? null : _send,
            child: Text(_busy ? s.supplierSending : s.supplierSubmit),
          ),
        ],
      ),
    );
  }
}

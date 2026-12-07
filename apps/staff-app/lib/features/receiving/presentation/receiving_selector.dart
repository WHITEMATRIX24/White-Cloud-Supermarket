import 'package:flutter/material.dart';
import 'package:white_cloud_staff/core/theme/app_spacing.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/core/widgets/widgets.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class ReceivingSelector extends StatefulWidget {
  const ReceivingSelector({
    required this.title,
    required this.search,
    super.key,
  });

  final String title;
  final Future<Result<List<ReceivingChoice>>> Function(String) search;

  @override
  State<ReceivingSelector> createState() => _ReceivingSelectorState();
}

class _ReceivingSelectorState extends State<ReceivingSelector> {
  final _search = TextEditingController();
  late var _results = widget.search('');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submit() =>
      setState(() => _results = widget.search(_search.text.trim()));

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
            decoration: InputDecoration(
              labelText: context.l10n.staffSearchOptions,
              suffixIcon: IconButton(
                tooltip: context.l10n.staffSearchOptions,
                onPressed: _submit,
                icon: const Icon(Icons.search),
              ),
            ),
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
                  return EmptyView(message: context.l10n.staffNoWork);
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
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
    ],
  );
}

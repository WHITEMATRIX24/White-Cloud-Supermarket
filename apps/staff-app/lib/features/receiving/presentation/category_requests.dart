import 'package:flutter/material.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/l10n/failure_l10n.dart';

class CategoryRequestDialog extends StatefulWidget {
  const CategoryRequestDialog(this.repository, {super.key});
  final ReceivingRepository repository;
  @override
  State<CategoryRequestDialog> createState() => _CategoryRequestDialogState();
}

class _CategoryRequestDialogState extends State<CategoryRequestDialog> {
  final name = TextEditingController(), reason = TextEditingController();
  ReceivingChoice? parent;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || name.text.trim().length < 2 || reason.text.trim().length < 3) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final r = await widget.repository.requestCategory({
      'name': name.text.trim(),
      'reason': reason.text.trim(),
      'parent_id': parent?.id,
    });
    if (!mounted) return;
    if (r.isOk) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      busy = false;
      error =
          r.failureOrNull?.localizedMessage(context) ??
          'Unable to submit request';
    });
  }

  Future<void> chooseParent() async {
    final r = await widget.repository.choices(ReceivingOption.categories, '');
    if (!mounted) return;
    if (!r.isOk) {
      setState(() => error = r.failureOrNull?.localizedMessage(context));
      return;
    }
    final choice = await showDialog<ReceivingChoice>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Parent category'),
        children: [
          for (final c in r.valueOrNull ?? const <ReceivingChoice>[])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c),
              child: Text(c.label),
            ),
        ],
      ),
    );
    if (mounted && choice != null) setState(() => parent = choice);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Request a new category'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            maxLength: 120,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Category name'),
            onChanged: (_) => setState(() {}),
          ),
          ListTile(
            title: Text(parent?.label ?? 'Top-level category'),
            subtitle: const Text('Choose a parent for a subcategory'),
            onTap: busy ? null : chooseParent,
            trailing: parent == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    onPressed: busy
                        ? null
                        : () => setState(() => parent = null),
                    icon: const Icon(Icons.clear),
                  ),
          ),
          TextField(
            controller: reason,
            maxLength: 500,
            maxLines: 3,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'Why is this category needed?',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const Text(
            'Your store Admin reviews the request. It becomes selectable after approval.',
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed:
            busy || name.text.trim().length < 2 || reason.text.trim().length < 3
            ? null
            : send,
        child: Text(busy ? 'Sending...' : 'Send request'),
      ),
    ],
  );
}

class CategoryRequestHistory extends StatefulWidget {
  const CategoryRequestHistory(this.repository, {super.key});
  final ReceivingRepository repository;
  @override
  State<CategoryRequestHistory> createState() => _CategoryRequestHistoryState();
}

class _CategoryRequestHistoryState extends State<CategoryRequestHistory> {
  final pages = <String>[];
  late var future = widget.repository.categoryRequests();
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('My category requests'),
    content: SizedBox(
      width: 400,
      height: 340,
      child: FutureBuilder(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final failure = snapshot.data?.failureOrNull;
          if (failure != null) {
            return Center(child: Text(failure.localizedMessage(context)));
          }
          final data = snapshot.data?.valueOrNull;
          final items = (data?['items'] as List?) ?? [];
          final next = data?['next_after'] as String?;
          return Column(
            children: [
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('No requests on this page'))
                    : ListView(
                        children: [
                          for (final row
                              in items.whereType<Map<Object?, Object?>>())
                            ListTile(
                              title: Text(row['name'].toString()),
                              subtitle: Text(
                                '${row['status']}\n${row['decision_reason'] ?? row['reason'] ?? ''}',
                              ),
                            ),
                        ],
                      ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: pages.isEmpty
                        ? null
                        : () => setState(() {
                            pages.removeLast();
                            future = widget.repository.categoryRequests(
                              after: pages.lastOrNull,
                            );
                          }),
                    child: const Text('Previous'),
                  ),
                  TextButton(
                    onPressed: next == null
                        ? null
                        : () => setState(() {
                            pages.add(next);
                            future = widget.repository.categoryRequests(
                              after: next,
                            );
                          }),
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

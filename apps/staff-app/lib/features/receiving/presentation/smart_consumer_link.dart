import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';
import 'package:white_cloud_staff/features/receiving/domain/receiving.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

Uri? smartConsumerUri(BarcodeQuery query) {
  final code = query.barcode.trim();
  if (query.scheme != BarcodeScheme.gtin ||
      !BarcodeScheme.gtin.accepts(code) ||
      RegExp(r'^0+$').hasMatch(code)) {
    return null;
  }
  return Uri.https('smartconsumer.org.in', '/01/${code.padLeft(14, '0')}');
}

final _reference = FutureProvider.autoDispose
    .family<Map<String, Object?>?, ({StaffScope scope, String gtin})>((
      ref,
      key,
    ) async {
      final result = await ref
          .watch(staffApiProvider)
          .request<Map<String, Object?>?>(
            'GET',
            '/v1/staff/stores/${key.scope.storeId}/smart-consumer/${key.gtin}',
            (body) => body == null ? null : jsonObject(body),
            staffId: key.scope.staffId,
          );
      return result.valueOrNull;
    });

class SmartConsumerCard extends ConsumerWidget {
  const SmartConsumerCard({
    required this.query,
    required this.scope,
    this.onUse,
    super.key,
  });
  final BarcodeQuery query;
  final StaffScope scope;
  final void Function(String, String?)? onUse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uri = smartConsumerUri(query);
    if (uri == null) return const SizedBox.shrink();
    final key = (scope: scope, gtin: uri.pathSegments.last);
    final provider = _reference(key);
    final state = ref.watch(provider);
    final data = state.asData?.value;
    final photos = (data?['photos'] as Map?)?.cast<String, String>() ?? {};
    final status =
        (data?['photo_status'] as Map?)?.cast<String, String>() ?? {};
    final s = context.l10n;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'GS1 Smart Consumer',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (!state.isLoading)
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).refreshIndicatorSemanticLabel,
                    onPressed: () => ref.invalidate(provider),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
              ],
            ),
            if (state.isLoading)
              const LinearProgressIndicator()
            else if (data == null)
              Text(s.gs1Missing)
            else ...[
              Text(
                [data['brand'], data['name']].whereType<String>().join('  '),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (photos.isNotEmpty)
                Row(
                  spacing: 10,
                  children: [
                    for (final entry in photos.entries)
                      Expanded(
                        child: Column(
                          children: [
                            InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (ctx) => Dialog.fullscreen(
                                  child: Scaffold(
                                    appBar: AppBar(
                                      title: Text(data['name']! as String),
                                    ),
                                    body: Center(
                                      child: InteractiveViewer(
                                        maxScale: 8,
                                        child: Image.memory(
                                          base64Decode(entry.value),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              child: Image.memory(
                                base64Decode(entry.value),
                                height: 116,
                                cacheHeight: 340,
                                fit: BoxFit.contain,
                              ),
                            ),
                            Text(entry.key == 'front' ? s.gs1Front : s.gs1Back),
                          ],
                        ),
                      ),
                  ],
                )
              else if (!status.containsValue('failed'))
                Text(s.gs1NoPhoto),
              for (final side in ['front', 'back'])
                if (status[side] == 'failed' ||
                    status[side] == 'duplicate' ||
                    (photos.isNotEmpty && status[side] == 'missing'))
                  Text(
                    '${side == 'front' ? s.gs1Front : s.gs1Back} · ${switch (status[side]) {
                      'failed' => s.gs1PhotoFailed,
                      'duplicate' => s.gs1PhotoDuplicate,
                      _ => s.gs1NoPhoto,
                    }}',
                  ),
              if (data['description'] != data['name'] &&
                  data['description'] is String)
                Text(data['description']! as String),
              if (data['category'] case final String category) Text(category),
              Text(
                [
                  data['manufacturer'],
                  data['country'],
                ].whereType<String>().join(', '),
              ),
              if (onUse != null)
                OutlinedButton(
                  onPressed: () =>
                      onUse!(data['name']! as String, data['brand'] as String?),
                  child: Text(s.gs1Use),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

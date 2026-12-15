import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

class VerificationPhoto extends StatefulWidget {
  const VerificationPhoto({
    super.key,
    required this.title,
    required this.initialBytes,
    required this.load,
    required this.onZoom,
  });

  final String title;
  final Uint8List? initialBytes;
  final Future<Uint8List?> Function() load;
  final VoidCallback? onZoom;

  @override
  State<VerificationPhoto> createState() => _VerificationPhotoState();
}

class _VerificationPhotoState extends State<VerificationPhoto> {
  late Future<Uint8List?> _bytes = widget.initialBytes == null
      ? widget.load()
      : Future.value(widget.initialBytes);

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FutureBuilder<Uint8List?>(
            future: _bytes,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final bytes = snapshot.data;
              if (bytes == null || bytes.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Icon(Icons.broken_image_outlined, size: 32),
                      const SizedBox(height: 8),
                      Text(
                        s.receiverVerifyPhotoUnavailable,
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: widget.onZoom == null
                            ? null
                            : () {
                                setState(() => _bytes = widget.load());
                              },
                        child: Text(s.receiverVerifyPhotoRetry),
                      ),
                    ],
                  ),
                );
              }
              return Semantics(
                label: widget.title,
                image: true,
                child: InkWell(
                  onTap: widget.onZoom,
                  child: SizedBox(
                    height: 230,
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Center(child: Text(s.receiverVerifyPhotoUnavailable)),
                    ),
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: s.receiverVerifyPhotoZoom,
                  onPressed: widget.onZoom,
                  icon: const Icon(Icons.zoom_in_rounded),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: widget.onZoom,
            icon: const Icon(Icons.open_in_full_rounded, size: 18),
            label: Text(s.receiverVerifyPhotoZoom),
          ),
        ],
      ),
    );
  }
}

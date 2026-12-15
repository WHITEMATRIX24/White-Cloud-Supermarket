import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/theme/app_theme.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';

class AvailabilityCard extends ConsumerStatefulWidget {
  const AvailabilityCard(this.scope, {super.key});
  final StaffScope scope;

  @override
  ConsumerState<AvailabilityCard> createState() => _AvailabilityCardState();
}

class _AvailabilityCardState extends ConsumerState<AvailabilityCard>
    with WidgetsBindingObserver {
  Timer? _timer;
  String _status = 'OFFLINE';
  String _preference = 'OFFLINE';
  bool _busy = false;
  bool _loaded = false;
  bool _error = false;
  bool _foreground = true;

  bool get _authorized {
    final grant = ref.read(selectedGrantProvider);
    return mounted &&
        grant?.role == widget.scope.role &&
        grant?.storeId == widget.scope.storeId &&
        ref.read(authControllerProvider).asData?.value?.id ==
            widget.scope.staffId;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_sync());
    });
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _foreground) unawaited(_sync(heartbeat: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && mounted) unawaited(_sync(heartbeat: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _sync({String? preference, bool heartbeat = false}) async {
    if (_busy || !_authorized) return;
    setState(() => _busy = true);
    final scope = widget.scope;
    final path =
        '/v1/staff/stores/${scope.storeId}/availability/${scope.role.code}';
    final result = await ref
        .read(staffApiProvider)
        .request(
          preference != null
              ? 'PUT'
              : heartbeat
              ? 'POST'
              : 'GET',
          heartbeat && preference == null ? '$path/heartbeat' : path,
          jsonObject,
          body: preference == null ? null : {'status': preference},
          staffId: scope.staffId,
        );
    if (!mounted) return;
    if (!_authorized) {
      setState(() => _busy = false);
      return;
    }
    final data = result.valueOrNull;
    setState(() {
      _busy = false;
      _error = data == null;
      if (data != null) {
        _loaded = true;
        _status = data['status'] as String;
        _preference = data['preference'] as String;
      }
    });
  }

  String get _label => switch (_status) {
    'AVAILABLE' => 'Available',
    'BUSY' => 'Busy',
    'ON_BREAK' => 'On break',
    _ => 'Offline',
  };

  @override
  Widget build(BuildContext context) {
    final color = switch (_status) {
      'AVAILABLE' => StaffColors.mintInk,
      'BUSY' => StaffColors.indigo,
      'ON_BREAK' => StaffColors.amberInk,
      _ => StaffColors.muted,
    };
    final label = _loaded && !_error ? _label : 'Not confirmed';
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.schedule_rounded, size: 20, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Work availability',
                        style: TextStyle(
                          fontSize: 12,
                          color: StaffColors.muted,
                        ),
                      ),
                      Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !_busy,
                  tooltip: 'Change work availability',
                  initialValue: _preference,
                  onSelected: (value) => _sync(preference: value),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'AVAILABLE', child: Text('Available')),
                    PopupMenuItem(value: 'ON_BREAK', child: Text('On break')),
                    PopupMenuItem(value: 'OFFLINE', child: Text('Offline')),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Change',
                          style: TextStyle(
                            color: StaffColors.indigo,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(
                          Icons.expand_more_rounded,
                          color: StaffColors.indigo,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (_error)
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Connection unavailable. Status not confirmed.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => _sync(),
                    child: const Text('Retry'),
                  ),
                ],
              )
            else
              Text(
                _status == 'BUSY'
                    ? 'Finish your current work before receiving another assignment.'
                    : 'Availability expires after 5 minutes without an app connection.',
                style: const TextStyle(fontSize: 11, color: StaffColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

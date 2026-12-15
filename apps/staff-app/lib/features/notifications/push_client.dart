import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:white_cloud_staff/app/router/app_router.dart';
import 'package:white_cloud_staff/features/auth/presentation/auth_controller.dart';

Future<void> initializePush() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // A build without google-services.json still supports the server inbox.
  }
}

Future<void> clearPushRegistration() async {
  if (Firebase.apps.isEmpty) return;
  try {
    await FirebaseMessaging.instance.setAutoInitEnabled(false);
    await FirebaseMessaging.instance.unregister().timeout(
      const Duration(seconds: 4),
    );
  } catch (_) {
    // Revoking the authenticated backend session also invalidates delivery.
  }
}

final pushClientProvider = Provider<PushClient>((ref) {
  final client = PushClient(
    currentUser: () => ref.read(authControllerProvider).asData?.value?.id,
    registerDevice: (user, fid) async {
      final result = await ref
          .read(staffApiProvider)
          .request(
            'PUT',
            '/v1/staff/push-device',
            (_) {},
            body: {'token': fid},
            staffId: user,
          );
      return result.isOk;
    },
    unregisterDevice: (user) async {
      final result = await ref
          .read(staffApiProvider)
          .request('DELETE', '/v1/staff/push-device', (_) {}, staffId: user);
      return result.isOk;
    },
    openInbox: () => ref.read(routerProvider).go('/notifications'),
  );
  ref.listen(authControllerProvider, (previous, next) {
    final before = previous?.asData?.value?.id;
    final after = next.asData?.value?.id;
    if (before != after) {
      client.accountChanged();
    }
  });
  ref.onDispose(client.dispose);
  client.start();
  return client;
});

final pushForegroundProvider = StreamProvider<int>(
  (ref) => ref.watch(pushClientProvider).foreground.stream,
);

class PushClient with WidgetsBindingObserver {
  PushClient({
    required this.currentUser,
    required this.registerDevice,
    required this.unregisterDevice,
    required this.openInbox,
  });
  final String? Function() currentUser;
  final Future<bool> Function(String, String) registerDevice;
  final Future<bool> Function(String) unregisterDevice;
  final VoidCallback openInbox;
  final changes = StreamController<void>.broadcast();
  final foreground = StreamController<int>.broadcast();
  static const _phoneAlerts = MethodChannel('white_cloud/phone_alerts');
  int _foregroundCount = 0;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _closed = false;
  bool _busy = false;
  bool _pendingOpen = false;
  int _generation = 0;
  Completer<bool>? _registration;
  String? _expected;
  String? _registeredUser;
  bool get configured =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      Firebase.apps.isNotEmpty;
  String _key(String user) => 'wc.push.opt-in.$user';

  Future<bool> optedIn() async {
    final user = currentUser();
    if (user == null) return false;
    return (await SharedPreferences.getInstance()).getBool(_key(user)) ?? false;
  }

  void start() {
    WidgetsBinding.instance.addObserver(this);
    if (!configured) return;
    final messaging = FirebaseMessaging.instance;
    _phoneAlerts.setMethodCallHandler((call) async {
      if (call.method == 'alertTapped') {
        await _consumeLocalTap();
      }
    });
    unawaited(_consumeLocalTap());
    _subscriptions.add(
      messaging.onRegistered.listen((fid) async {
        final user = currentUser();
        final expected = _expected;
        final generation = _generation;
        if (_closed || user == null || user != expected || !await optedIn()) {
          return;
        }
        if (_closed || generation != _generation || currentUser() != user) {
          return;
        }
        var ok = false;
        try {
          ok = await registerDevice(user, fid);
        } catch (_) {}
        if (_closed || generation != _generation) return;
        if (ok) _registeredUser = user;
        if (_registration case final completer? when !completer.isCompleted) {
          completer.complete(ok);
        }
      }),
    );
    _subscriptions.add(
      messaging.onUnregistered.listen((_) async {
        final user = _registeredUser;
        if (user != null && currentUser() == user) {
          try {
            await unregisterDevice(user);
          } catch (_) {}
          _registeredUser = null;
        }
      }),
    );
    _subscriptions.add(
      FirebaseMessaging.onMessage.listen((message) {
        if (!_closed && currentUser() != null) {
          changes.add(null);
          foreground.add(++_foregroundCount);
          unawaited(_showForeground(message));
        }
      }),
    );
    _subscriptions.add(
      FirebaseMessaging.onMessageOpenedApp.listen((_) => _open()),
    );
    unawaited(
      messaging
          .getInitialMessage()
          .then((message) {
            if (message != null && !_closed) _open();
          })
          .catchError((Object _) {}),
    );
    unawaited(Future<void>.microtask(sync));
  }

  Future<void> _consumeLocalTap() async {
    try {
      if (await _phoneAlerts.invokeMethod<bool>('consumeTap') == true &&
          !_closed) {
        _open();
      }
    } catch (_) {}
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final user = currentUser();
    final generation = _generation;
    final id = message.data['notice_id'];
    if (user == null || id is! String || id.isEmpty) return;
    try {
      if (!await optedIn() ||
          _closed ||
          currentUser() != user ||
          _generation != generation ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      await _phoneAlerts.invokeMethod<bool>('show', {'id': id});
    } catch (_) {}
  }

  void _open() {
    if (_closed) return;
    if (currentUser() == null) {
      _pendingOpen = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_closed && currentUser() != null) openInbox();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void accountChanged() {
    _generation++;
    _expected = null;
    _registeredUser = null;
    if (_registration case final c? when !c.isCompleted) c.complete(false);
    if (_pendingOpen && currentUser() != null) {
      _pendingOpen = false;
      _open();
    }
    unawaited(sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_closed) changes.add(null);
      unawaited(sync());
    }
  }

  Future<void> sync() async {
    if (_closed || !configured || currentUser() == null) return;
    try {
      if (await optedIn()) {
        final status = await FirebaseMessaging.instance
            .getNotificationSettings();
        if (status.authorizationStatus == AuthorizationStatus.authorized ||
            status.authorizationStatus == AuthorizationStatus.provisional) {
          await _register();
        } else {
          final user = currentUser();
          if (user != null) await unregisterDevice(user);
        }
      }
    } catch (_) {}
  }

  Future<bool> _register() async {
    final user = currentUser();
    if (_closed || !configured || user == null || _busy) return false;
    _busy = true;
    _expected = user;
    final generation = _generation;
    final completer = Completer<bool>();
    _registration = completer;
    try {
      await FirebaseMessaging.instance.register().timeout(
        const Duration(seconds: 15),
      );
      return await completer.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      return false;
    } finally {
      _registration = null;
      _busy = false;
      if (generation != _generation && !_closed) unawaited(sync());
    }
  }

  Future<String> enable() async {
    final user = currentUser();
    if (!configured || user == null) {
      return 'Push is not configured for this build.';
    }
    try {
      final permission = await FirebaseMessaging.instance.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        return 'Notifications are disabled in device settings.';
      }
      if (_closed || currentUser() != user) {
        return 'Sign in again to enable alerts.';
      }
      await (await SharedPreferences.getInstance()).setBool(_key(user), true);
      return await _register()
          ? 'Phone alerts enabled.'
          : 'Registration not confirmed. Try again.';
    } catch (_) {
      return 'Phone alert registration unavailable.';
    }
  }

  Future<String> disable() async {
    final user = currentUser();
    if (user == null) return 'Sign in to change alerts.';
    try {
      await (await SharedPreferences.getInstance()).setBool(_key(user), false);
      _generation++;
      _expected = null;
      if (_registration case final c? when !c.isCompleted) c.complete(false);
      final removed = await unregisterDevice(user);
      await clearPushRegistration();
      return removed
          ? 'Phone alerts disabled.'
          : 'Server removal not confirmed. Try again.';
    } catch (_) {
      return 'Unable to confirm removal. Try again.';
    }
  }

  void dispose() {
    _closed = true;
    if (configured) _phoneAlerts.setMethodCallHandler(null);
    if (_registration case final c? when !c.isCompleted) {
      c.complete(false);
    }
    WidgetsBinding.instance.removeObserver(this);
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    unawaited(changes.close());
    unawaited(foreground.close());
  }
}

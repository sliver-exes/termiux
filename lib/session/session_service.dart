import 'dart:io';

import 'package:flutter/services.dart';

/// Android foreground service that keeps the process (and so the SSH
/// sessions) alive in the background. Native side: `SessionService.kt`,
/// channel `termiux/session_service`. A no-op on other platforms and in tests.
class SessionServiceBridge {
  SessionServiceBridge({this.enabled});

  /// Overrides the platform check (tests).
  final bool? enabled;
  static const _channel = MethodChannel('termiux/session_service');
  int _last = 0;
  int _count = 0;
  DateTime? _failedAt;

  bool get _on => enabled ?? Platform.isAndroid;

  /// Called for the notification actions: `openConnections` (tap) and
  /// `disconnectAll`.
  void Function(String action)? onAction;

  /// Starts listening to native notification actions (Android only).
  void listen() {
    if (!_on) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'notificationAction') {
        handleAction(call.arguments as String? ?? '');
      } else if (call.method == 'serviceTimedOut') {
        handleTimeout();
      }
    });
    _fetchInitialAction();
  }

  // The notification tap that cold-started the app: native keeps it until
  // Dart's handler exists and hands it over once.
  Future<void> _fetchInitialAction() async {
    try {
      final action = await _channel.invokeMethod<String>('getInitialAction');
      if (action != null && action.isNotEmpty) {
        handleAction(action);
      }
    } on MissingPluginException {
      // Native side not present.
    } on PlatformException {
      // Nothing to deliver.
    }
  }

  void handleAction(String action) => onAction?.call(action);

  /// Android 15 stopped the dataSync service after its time cap. Start it
  /// again for the sessions still open; refused while the app is in the
  /// background, in which case the next [update] retries.
  void handleTimeout() {
    final count = _count;
    _last = 0;
    update(count);
  }

  void update(int liveSessions) {
    _count = liveSessions;
    if (!_on || liveSessions == _last) {
      return;
    }
    // After a refused start, retry at most every 30 s, not on every change.
    final failed = _failedAt;
    if (_last == -1 &&
        failed != null &&
        DateTime.now().difference(failed) < const Duration(seconds: 30)) {
      return;
    }
    _last = liveSessions;
    _invoke(liveSessions > 0 ? 'start' : 'stop', <String, Object?>{
      'count': liveSessions,
    });
  }

  Future<void> _invoke(String method, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Native side not present: sessions just live as long as the app does.
    } on PlatformException {
      // Notification permission refused: keep going without the service, and
      // let the next update try again.
      _last = -1;
      _failedAt = DateTime.now();
    }
  }
}

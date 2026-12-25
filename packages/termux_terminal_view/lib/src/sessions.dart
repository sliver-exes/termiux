import 'dart:async';

import 'package:flutter/services.dart';

import 'controller.dart';

/// Native sessions kept per [TermuxTerminalController.sessionId], reachable
/// while no view shows them.
class TermuxSessions {
  const TermuxSessions._();

  static const _channel = MethodChannel(
    '${TermuxTerminalController.viewType}/sessions',
  );

  static final Map<String, void Function(Uint8List)> _inputListeners = {};
  static bool _handlerSet = false;

  /// Receives what the emulator of session [id] writes while no view shows
  /// it (replies to DA, CPR and colour queries), so it can reach the shell.
  static void listen(String id, void Function(Uint8List data) onInput) {
    _inputListeners[id] = onInput;
    if (_handlerSet) return;
    _handlerSet = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'input') return null;
      final args = call.arguments as Map<Object?, Object?>;
      final data = args['data'];
      final cb = _inputListeners[args['id']];
      if (cb != null && data is Uint8List) cb(data);
      return null;
    });
  }

  /// Stops delivering detached input for [id].
  static void unlisten(String id) => _inputListeners.remove(id);

  /// Remote output for the session [id]. False when no such native session
  /// exists (it was never shown, or was released).
  static Future<bool> write(String id, Uint8List data) async {
    try {
      return await _channel.invokeMethod<bool>('write', {
            'id': id,
            'data': data,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Ends the session [id] and drops its emulator.
  static Future<void> release(String id) async {
    try {
      await _channel.invokeMethod<void>('release', {'id': id});
    } on MissingPluginException {
      // No native side (not Android).
    } on PlatformException {
      // Already gone.
    }
  }
}

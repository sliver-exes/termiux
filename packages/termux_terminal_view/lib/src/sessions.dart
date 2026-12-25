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

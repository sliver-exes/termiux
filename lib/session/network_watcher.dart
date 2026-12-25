import 'dart:io';

import 'package:flutter/services.dart';

/// Android tells us when the default network changes (Wi-Fi to mobile data,
/// a new Wi-Fi, back online). Native side: `NetworkWatcher.kt`, channel
/// `termiux/network`. A no-op on other platforms and in tests.
class NetworkChangeBridge {
  NetworkChangeBridge({this.enabled});

  /// Overrides the platform check (tests).
  final bool? enabled;
  static const _channel = MethodChannel('termiux/network');

  bool get _on => enabled ?? Platform.isAndroid;

  /// Calls [onChange] on every change of the default network.
  void listen(void Function() onChange) {
    if (!_on) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'defaultNetworkChanged') onChange();
    });
  }
}

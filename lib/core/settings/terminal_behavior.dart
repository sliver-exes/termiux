import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:termiux/core/settings/app_preferences.dart';

/// Applies the Settings > Terminal "Keep screen on" and "Orientation"
/// choices while a terminal screen is open, and undoes them on [release].
/// Defaults (off, auto) leave the platform behaviour untouched.
class TerminalBehavior {
  TerminalBehavior({
    AppPreferences? prefs,
    MethodChannel? channel,
    this.onOrientation,
  }) : _prefs = prefs ?? AppPreferences.instance,
       _channel = channel ?? const MethodChannel('termiux/privacy');

  final AppPreferences _prefs;
  final MethodChannel _channel;

  /// Test hook: receives the orientation list passed to the platform.
  final void Function(List<DeviceOrientation> orientations)? onOrientation;

  static List<DeviceOrientation> orientationsFor(String name) => switch (name) {
    'portrait' => const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ],
    'landscape' => const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ],
    _ => const <DeviceOrientation>[],
  };

  void attach() {
    _prefs.addListener(apply);
    apply();
  }

  void apply() {
    _setOrientations(orientationsFor(_prefs.orientation));
    _setKeepOn(_prefs.keepScreenOn);
  }

  void release() {
    _prefs.removeListener(apply);
    _setOrientations(const []);
    _setKeepOn(false);
  }

  void _setOrientations(List<DeviceOrientation> o) {
    onOrientation?.call(o);
    if (onOrientation == null) {
      SystemChrome.setPreferredOrientations(o);
    }
  }

  void _setKeepOn(bool on) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _channel
        .invokeMethod<void>('setKeepScreenOn', <String, Object?>{'on': on})
        .catchError((Object _) {});
  }
}

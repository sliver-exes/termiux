import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:termiux/core/settings/app_preferences.dart';

/// Applies the Settings > Terminal "Keep screen on" and "Orientation"
/// choices while a terminal screen is open, and undoes them on [release].
/// Defaults (off, auto) leave the platform behaviour untouched.
class TerminalBehavior with WidgetsBindingObserver {
  TerminalBehavior({
    AppPreferences? prefs,
    MethodChannel? channel,
    this.onOrientation,
    this.onChrome,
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

  /// Test hook: receives the system UI mode passed to the platform.
  final void Function(SystemUiMode mode)? onChrome;

  // Terminal screens alive at once (a tab swap builds the new screen before
  // the old one is disposed): the bars come back only when the last leaves.
  static int _open = 0;
  bool _attached = false;
  bool _paused = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    _open++;
    _prefs.addListener(apply);
    WidgetsBinding.instance.addObserver(this);
    apply();
  }

  void apply() {
    _setOrientations(orientationsFor(_prefs.orientation));
    _setKeepOn(_prefs.keepScreenOn);
    _setChrome(_prefs.fullscreenTerminal && !_paused);
  }

  void release() {
    if (!_attached) return;
    _attached = false;
    _open--;
    _prefs.removeListener(apply);
    WidgetsBinding.instance.removeObserver(this);
    _setOrientations(const []);
    _setKeepOn(false);
    if (_open <= 0) {
      _open = 0;
      _setChrome(false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive;
    if (away == _paused) return;
    _paused = away;
    apply();
  }

  void _setChrome(bool immersive) {
    final mode =
        immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge;
    onChrome?.call(mode);
    if (onChrome == null) {
      SystemChrome.setEnabledSystemUIMode(mode);
    }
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

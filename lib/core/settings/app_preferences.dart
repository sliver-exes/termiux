import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:termiux/data/repositories/app_settings_repository.dart';

/// App-wide look settings that must apply live at the app root. Screens write
/// through the setters (persisted), the root listens.
class AppPreferences extends ChangeNotifier {
  AppPreferences({AppSettingsRepository? repository})
    : _repo = repository ?? AppSettingsRepository.instance;

  static final AppPreferences instance = AppPreferences();

  final AppSettingsRepository _repo;

  double _displayScale = 1;
  AccentChoice _accent = AccentChoice.defaultChoice;
  bool _reduceTransparency = false;

  AccentChoice get accent => _accent;

  /// Swaps blur and translucency for solid tinted surfaces.
  bool get reduceTransparency => _reduceTransparency;

  /// UI scale, 0.85 to 1.30. Does not affect the terminal font size.
  double get displayScale => _displayScale;

  Future<void> load() async {
    try {
      _displayScale = await _repo.getDisplayScale();
      _accent = await _repo.getAccent();
      _reduceTransparency = await _repo.getReduceTransparency();
    } on Object {
      // Keep the defaults.
    }
    notifyListeners();
  }

  void setDisplayScale(double value) {
    final v = clampDisplayScale(value);
    if (v == _displayScale) {
      return;
    }
    _displayScale = v;
    notifyListeners();
    unawaited(_repo.setDisplayScale(v).catchError((Object _) {}));
  }

  void setAccent(AccentChoice value) {
    if (value == _accent) {
      return;
    }
    _accent = value;
    notifyListeners();
    unawaited(_repo.setAccent(value).catchError((Object _) {}));
  }

  void setReduceTransparency(bool value) {
    if (value == _reduceTransparency) {
      return;
    }
    _reduceTransparency = value;
    notifyListeners();
    unawaited(_repo.setReduceTransparency(value).catchError((Object _) {}));
  }
}

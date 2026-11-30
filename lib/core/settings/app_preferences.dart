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

  bool _confirmDelete = false;
  bool _keepScreenOn = false;
  bool _fullscreenTerminal = true;
  String _orientation = 'auto';
  String _extraKeysBar = 'always';

  /// Ask before deleting hosts and snippets (Undo is offered either way).
  /// Keys and identities always ask.
  bool get confirmDelete => _confirmDelete;

  /// Hide the status and navigation bars while a terminal is open.
  bool get fullscreenTerminal => _fullscreenTerminal;

  /// Keep the screen awake while a terminal is open.
  bool get keepScreenOn => _keepScreenOn;

  /// Extra keys bar: 'auto' (only with the on-screen keyboard), 'always'
  /// or 'never'.
  String get extraKeysBar => _extraKeysBar;

  /// Terminal orientation: 'auto' (follow the device), 'portrait' or
  /// 'landscape'.
  String get orientation => _orientation;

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
      _confirmDelete = await _repo.getConfirmDelete();
      _keepScreenOn = await _repo.getKeepScreenOn();
      _fullscreenTerminal = await _repo.getFullscreenTerminal();
      _orientation = await _repo.getTerminalOrientation();
      _extraKeysBar = await _repo.getExtraKeysBar();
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

  void setConfirmDelete(bool value) {
    if (value == _confirmDelete) {
      return;
    }
    _confirmDelete = value;
    notifyListeners();
    unawaited(_repo.setConfirmDelete(value).catchError((Object _) {}));
  }

  void setFullscreenTerminal(bool value) {
    if (value == _fullscreenTerminal) {
      return;
    }
    _fullscreenTerminal = value;
    notifyListeners();
    unawaited(_repo.setFullscreenTerminal(value).catchError((Object _) {}));
  }

  void setKeepScreenOn(bool value) {
    if (value == _keepScreenOn) {
      return;
    }
    _keepScreenOn = value;
    notifyListeners();
    unawaited(_repo.setKeepScreenOn(value).catchError((Object _) {}));
  }

  void setExtraKeysBar(String value) {
    if (value == _extraKeysBar) {
      return;
    }
    _extraKeysBar = value;
    notifyListeners();
    unawaited(_repo.setExtraKeysBar(value).catchError((Object _) {}));
  }

  void setOrientation(String value) {
    if (value == _orientation) {
      return;
    }
    _orientation = value;
    notifyListeners();
    unawaited(_repo.setTerminalOrientation(value).catchError((Object _) {}));
  }
}

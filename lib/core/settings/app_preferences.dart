import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/ui/accent_choice.dart' show AccentChoice;

/// App-wide look settings that must apply live at the app root. Screens write
/// through the setters (persisted), the root listens.
class AppPreferences extends ChangeNotifier {
  AppPreferences({AppSettingsRepository? repository})
    : _repo = repository ?? AppSettingsRepository.instance;

  static final AppPreferences instance = AppPreferences();

  final AppSettingsRepository _repo;

  double _displayScale = 1;

  /// Live value of the display-size slider while it is being dragged (never
  /// written to disk). The app root scales by this when set, so the whole UI
  /// previews the size; null when no drag is in progress.
  final ValueNotifier<double?> previewDisplayScale = ValueNotifier<double?>(
    null,
  );
  AccentChoice _accent = AccentChoice.defaultChoice;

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

  /// UI scale, 0.85 to 1.30. Does not affect the terminal font size.
  double get displayScale => _displayScale;

  Future<void> load() async {
    try {
      _displayScale = await _repo.getDisplayScale();
      _accent = await _repo.getAccent();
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

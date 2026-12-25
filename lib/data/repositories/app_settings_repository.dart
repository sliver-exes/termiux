import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:termiux/view/terminal_visuals.dart' show TerminalThemeChoice;

class AppSettingsRepository {
  AppSettingsRepository._();

  static final AppSettingsRepository instance = AppSettingsRepository._();

  // App lock and privacy.
  static const _lockEnabledKey = 'app_lock_enabled';
  static const _lockTimeoutKey = 'app_lock_timeout';
  static const _hideRecentsKey = 'hide_in_recents';

  Future<bool> getAppLockEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_lockEnabledKey) ?? false;

  Future<void> setAppLockEnabled(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_lockEnabledKey, value);

  Future<AppLockTimeout> getAppLockTimeout() async => AppLockTimeout.fromName(
    (await SharedPreferences.getInstance()).getString(_lockTimeoutKey),
  );

  Future<void> setAppLockTimeout(AppLockTimeout value) async =>
      (await SharedPreferences.getInstance()).setString(
        _lockTimeoutKey,
        value.name,
      );

  Future<bool> getHideInRecents() async =>
      (await SharedPreferences.getInstance()).getBool(_hideRecentsKey) ?? false;

  Future<void> setHideInRecents(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_hideRecentsKey, value);

  // Terminal.
  static const _terminalThemeKey = 'terminal_theme';

  static const _brightBoldKey = 'terminal_bright_bold';
  static const _themeMigratedKey = 'terminal_theme_black_default';

  /// The old default was "ubuntu" (aubergine); users who still have it never
  /// chose it, so the first read moves them to the black default. A later
  /// explicit pick of Ubuntu is kept.
  Future<TerminalThemeChoice> getTerminalTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_terminalThemeKey);
    if (prefs.getBool(_themeMigratedKey) != true) {
      await prefs.setBool(_themeMigratedKey, true);
      if (stored == TerminalThemeChoice.ubuntu.name) {
        await prefs.setString(
          _terminalThemeKey,
          TerminalThemeChoice.terminalBlack.name,
        );
        return TerminalThemeChoice.terminalBlack;
      }
    }
    return TerminalThemeChoice.fromName(stored);
  }

  Future<bool> getBrightBold() async =>
      (await SharedPreferences.getInstance()).getBool(_brightBoldKey) ?? true;

  Future<void> setBrightBold(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_brightBoldKey, value);

  static const _remoteClipboardKey = 'terminal_remote_clipboard';

  /// Whether a server may write the clipboard with OSC 52 (tmux and vim
  /// yanks). On by default; each copy is announced in the terminal.
  Future<bool> getRemoteClipboard() async =>
      (await SharedPreferences.getInstance()).getBool(_remoteClipboardKey) ??
      true;

  Future<void> setRemoteClipboard(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(
        _remoteClipboardKey,
        value,
      );

  Future<void> setTerminalTheme(TerminalThemeChoice value) async =>
      (await SharedPreferences.getInstance()).setString(
        _terminalThemeKey,
        value.name,
      );

  // Terminal font, size and scrollback.
  static const _fontKey = 'terminal_font';
  static const _fontSizeKey = 'terminal_font_size';
  static const _scrollbackKey = 'terminal_scrollback';

  Future<TerminalFont> getTerminalFont() async => TerminalFont.fromName(
    (await SharedPreferences.getInstance()).getString(_fontKey),
  );

  Future<void> setTerminalFont(TerminalFont value) async =>
      (await SharedPreferences.getInstance()).setString(_fontKey, value.name);

  Future<double> getTerminalFontSize() async {
    final v = (await SharedPreferences.getInstance()).getDouble(_fontSizeKey);
    return v == null ? terminalFontSizeDefault : clampTerminalFontSize(v);
  }

  Future<void> setTerminalFontSize(double value) async =>
      (await SharedPreferences.getInstance()).setDouble(
        _fontSizeKey,
        clampTerminalFontSize(value),
      );

  Future<int> getTerminalScrollback() async => sanitizeScrollback(
    (await SharedPreferences.getInstance()).getInt(_scrollbackKey),
  );

  Future<void> setTerminalScrollback(int value) async =>
      (await SharedPreferences.getInstance()).setInt(
        _scrollbackKey,
        sanitizeScrollback(value),
      );

  // Appearance.
  static const _accentKey = 'accent_colour';
  static const _reduceTransparencyKey = 'reduce_transparency';

  Future<AccentChoice> getAccent() async => AccentChoice.fromName(
    (await SharedPreferences.getInstance()).getString(_accentKey),
  );

  Future<void> setAccent(AccentChoice value) async =>
      (await SharedPreferences.getInstance()).setString(_accentKey, value.name);

  Future<bool> getReduceTransparency() async =>
      (await SharedPreferences.getInstance()).getBool(_reduceTransparencyKey) ??
      false;

  Future<void> setReduceTransparency(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(
        _reduceTransparencyKey,
        value,
      );

  static const _displayScaleKey = 'display_scale';

  Future<double> getDisplayScale() async {
    final v = (await SharedPreferences.getInstance()).getDouble(
      _displayScaleKey,
    );
    return v == null ? 1.0 : clampDisplayScale(v);
  }

  Future<void> setDisplayScale(double value) async =>
      (await SharedPreferences.getInstance()).setDouble(
        _displayScaleKey,
        clampDisplayScale(value),
      );

  // Recent hosts (most recent first), for the "+" picker.
  static const _recentHostsKey = 'recent_host_ids';
  static const recentHostsMax = 5;

  Future<List<String>> getRecentHostIds() async =>
      (await SharedPreferences.getInstance()).getStringList(_recentHostsKey) ??
      const [];

  Future<void> pushRecentHost(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = [
      id,
      ...(prefs.getStringList(_recentHostsKey) ?? const <String>[]).where(
        (e) => e != id,
      ),
    ];
    await prefs.setStringList(_recentHostsKey, ids.take(recentHostsMax).toList());
  }

  // Delete confirmations for hosts and snippets (Undo covers them). Keys and
  // identities always confirm.
  static const _confirmDeleteKey = 'confirm_delete_hosts_snippets';

  Future<bool> getConfirmDelete() async =>
      (await SharedPreferences.getInstance()).getBool(_confirmDeleteKey) ??
      false;

  Future<void> setConfirmDelete(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_confirmDeleteKey, value);

  // Terminal screen behaviour.
  static const _fullscreenTerminalKey = 'terminal_fullscreen';
  static const _keepScreenOnKey = 'terminal_keep_screen_on';
  static const _extraKeysBarKey = 'terminal_extra_keys_bar';
  static const _orientationKey = 'terminal_orientation';

  static const _terminalHintKey = 'terminal_hint_seen';

  /// The one-time "long-press to select, pinch to zoom" hint was shown.
  Future<bool> getTerminalHintSeen() async =>
      (await SharedPreferences.getInstance()).getBool(_terminalHintKey) ??
      false;

  Future<void> setTerminalHintSeen() async =>
      (await SharedPreferences.getInstance()).setBool(_terminalHintKey, true);

  Future<bool> getFullscreenTerminal() async =>
      (await SharedPreferences.getInstance()).getBool(_fullscreenTerminalKey) ??
      true;

  Future<void> setFullscreenTerminal(bool value) async =>
      (await SharedPreferences.getInstance())
          .setBool(_fullscreenTerminalKey, value);

  Future<bool> getKeepScreenOn() async =>
      (await SharedPreferences.getInstance()).getBool(_keepScreenOnKey) ??
      false;

  Future<void> setKeepScreenOn(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_keepScreenOnKey, value);

  static const _extraKeysDefaultV2 = 'extra_keys_default_v2';

  /// 'always' (default), 'auto' or 'never'. One-time migration: the old
  /// default was 'auto', so an install still on 'auto' (or unset) moves to
  /// 'always' once; 'never' and 'always' stay as chosen.
  Future<String> getExtraKeysBar() async {
    final prefs = await SharedPreferences.getInstance();
    var v = prefs.getString(_extraKeysBarKey);
    if (prefs.getBool(_extraKeysDefaultV2) != true) {
      if (v == null || v == 'auto') {
        v = 'always';
        await prefs.setString(_extraKeysBarKey, v);
      }
      await prefs.setBool(_extraKeysDefaultV2, true);
    }
    return v ?? 'always';
  }

  Future<void> setExtraKeysBar(String value) async =>
      (await SharedPreferences.getInstance()).setString(_extraKeysBarKey, value);

  Future<String> getTerminalOrientation() async =>
      (await SharedPreferences.getInstance()).getString(_orientationKey) ??
      'auto';

  Future<void> setTerminalOrientation(String value) async =>
      (await SharedPreferences.getInstance()).setString(_orientationKey, value);
}

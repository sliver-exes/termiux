// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appLockFiveMinutes => '5 minutes in background';

  @override
  String get stop => 'Stop';

  @override
  String get accentSetting => 'Accent colour';

  @override
  String get terminalFontPreview => 'user@host:~\$ ls -la';

  @override
  String get appLockOneMinute => '1 minute in background';

  @override
  String get appLockFailed => 'Authentication did not succeed.';

  @override
  String get appLockedTitle => 'Termiux is locked';

  @override
  String get accentGreen => 'Green';

  @override
  String get appLockUnavailable =>
      'Set up a screen lock (PIN, pattern, password or biometrics) in Android settings to use app lock.';

  @override
  String get start => 'Start';

  @override
  String get terminalFontSetting => 'Font';

  @override
  String get appLock => 'App lock';

  @override
  String get terminalFontSystem => 'System monospace';

  @override
  String get accentDynamic => 'Dynamic (Material You)';

  @override
  String get terminalThemeSetting => 'Terminal theme';

  @override
  String get accentPurple => 'Purple';

  @override
  String get appLockImmediately => 'Immediately';

  @override
  String get reduceTransparencySettingSubtitle =>
      'Solid surfaces instead of blur and glass. Faster on older devices and easier to read.';

  @override
  String get unlock => 'Unlock';

  @override
  String get appLockSubtitle =>
      'Ask for the device PIN, pattern, password or biometrics when opening the app. Stays on this device.';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get displaySizeSubtitle =>
      'Scales the whole app. The terminal font has its own size.';

  @override
  String get stopped => 'Stopped';

  @override
  String get displaySizeSetting => 'Display size';

  @override
  String get terminalFontSizeSubtitle =>
      '8 to 28. You can also pinch the terminal to zoom.';

  @override
  String get terminalThemeApp => 'App theme';

  @override
  String get running => 'Running';

  @override
  String get reduceTransparencySetting => 'Reduce transparency';

  @override
  String get terminalThemeBlack => 'Terminal (black)';

  @override
  String get appLockReason => 'Unlock Termiux';

  @override
  String get terminalFontSizeSetting => 'Font size';

  @override
  String get terminalThemeUbuntu => 'Ubuntu (aubergine)';

  @override
  String terminalFontSizeValue(String size) {
    return '$size pt';
  }

  @override
  String get terminalThemeDark => 'Dark';

  @override
  String get hideInRecents => 'Hide content in recent apps';

  @override
  String get hideInRecentsSubtitle =>
      'Blanks the app preview in the recent apps list and blocks screenshots.';

  @override
  String displaySizeValue(String percent) {
    return '$percent%';
  }

  @override
  String get appLockTimeout => 'Lock after';

  @override
  String get accentCrimson => 'Crimson red';

  @override
  String get brightBoldSetting => 'Bright bold colours';

  @override
  String get appTitle => 'Termiux';
}

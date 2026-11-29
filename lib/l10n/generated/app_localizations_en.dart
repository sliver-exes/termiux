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
  String get terminalScrollbackSubtitle =>
      'Lines kept for scrolling back. Less uses less memory. Applies to the next terminal you open.';

  @override
  String get storageType => 'Storage';

  @override
  String get online => 'Online';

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
  String get socketError =>
      'Cannot connect to the Proxmox host. Check the address and network.';

  @override
  String get accentDynamic => 'Dynamic (Material You)';

  @override
  String get timeoutError =>
      'Request timed out. Check whether the Proxmox API is reachable.';

  @override
  String get terminalThemeSetting => 'Terminal theme';

  @override
  String get accentPurple => 'Purple';

  @override
  String get formatError =>
      'The response is not valid JSON. Check that the address points to the Proxmox API.';

  @override
  String get appLockImmediately => 'Immediately';

  @override
  String get noPermission => 'No permission';

  @override
  String get rebootNode => 'Reboot node';

  @override
  String get node => 'Node';

  @override
  String get handshakeError =>
      'TLS certificate verification failed. Enable the self-signed certificate option and retry.';

  @override
  String get reduceTransparencySettingSubtitle =>
      'Solid surfaces instead of blur and glass. Faster on older devices and easier to read.';

  @override
  String get shutdownNode => 'Shutdown node';

  @override
  String get unlock => 'Unlock';

  @override
  String get appLockSubtitle =>
      'Ask for the device PIN, pattern, password or biometrics when opening the app. Stays on this device.';

  @override
  String get reboot => 'Reboot';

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
  String get ubuntuPromptSetting => 'Ubuntu-style prompt';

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
  String get shutdown => 'Shutdown';

  @override
  String get terminalScrollbackSetting => 'Scrollback';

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
  String get ubuntuPromptSettingSubtitle =>
      'Green user@host prompt and coloured ls/grep in node, container and VM serial shells, set when the first shell prompt appears. For the session only; nothing is changed on the server. Serial consoles also get the window size.';

  @override
  String get brightBoldSettingSubtitle =>
      'Draw bold text in the bright variant of the 8 basic colours, like xterm and most SSH clients.';

  @override
  String get appTitle => 'Termiux';
}

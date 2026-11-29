import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appLockFiveMinutes.
  ///
  /// In en, this message translates to:
  /// **'5 minutes in background'**
  String get appLockFiveMinutes;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @terminalScrollbackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lines kept for scrolling back. Less uses less memory. Applies to the next terminal you open.'**
  String get terminalScrollbackSubtitle;

  /// No description provided for @storageType.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storageType;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @accentSetting.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accentSetting;

  /// No description provided for @terminalFontPreview.
  ///
  /// In en, this message translates to:
  /// **'user@host:~\$ ls -la'**
  String get terminalFontPreview;

  /// No description provided for @appLockOneMinute.
  ///
  /// In en, this message translates to:
  /// **'1 minute in background'**
  String get appLockOneMinute;

  /// No description provided for @appLockFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication did not succeed.'**
  String get appLockFailed;

  /// No description provided for @appLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Termiux is locked'**
  String get appLockedTitle;

  /// No description provided for @accentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// No description provided for @appLockUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Set up a screen lock (PIN, pattern, password or biometrics) in Android settings to use app lock.'**
  String get appLockUnavailable;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @terminalFontSetting.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get terminalFontSetting;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @terminalFontSystem.
  ///
  /// In en, this message translates to:
  /// **'System monospace'**
  String get terminalFontSystem;

  /// No description provided for @socketError.
  ///
  /// In en, this message translates to:
  /// **'Cannot connect to the Proxmox host. Check the address and network.'**
  String get socketError;

  /// No description provided for @accentDynamic.
  ///
  /// In en, this message translates to:
  /// **'Dynamic (Material You)'**
  String get accentDynamic;

  /// No description provided for @timeoutError.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Check whether the Proxmox API is reachable.'**
  String get timeoutError;

  /// No description provided for @terminalThemeSetting.
  ///
  /// In en, this message translates to:
  /// **'Terminal theme'**
  String get terminalThemeSetting;

  /// No description provided for @accentPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get accentPurple;

  /// No description provided for @formatError.
  ///
  /// In en, this message translates to:
  /// **'The response is not valid JSON. Check that the address points to the Proxmox API.'**
  String get formatError;

  /// No description provided for @appLockImmediately.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get appLockImmediately;

  /// No description provided for @noPermission.
  ///
  /// In en, this message translates to:
  /// **'No permission'**
  String get noPermission;

  /// No description provided for @rebootNode.
  ///
  /// In en, this message translates to:
  /// **'Reboot node'**
  String get rebootNode;

  /// No description provided for @node.
  ///
  /// In en, this message translates to:
  /// **'Node'**
  String get node;

  /// No description provided for @handshakeError.
  ///
  /// In en, this message translates to:
  /// **'TLS certificate verification failed. Enable the self-signed certificate option and retry.'**
  String get handshakeError;

  /// No description provided for @reduceTransparencySettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Solid surfaces instead of blur and glass. Faster on older devices and easier to read.'**
  String get reduceTransparencySettingSubtitle;

  /// No description provided for @shutdownNode.
  ///
  /// In en, this message translates to:
  /// **'Shutdown node'**
  String get shutdownNode;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @appLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask for the device PIN, pattern, password or biometrics when opening the app. Stays on this device.'**
  String get appLockSubtitle;

  /// No description provided for @reboot.
  ///
  /// In en, this message translates to:
  /// **'Reboot'**
  String get reboot;

  /// No description provided for @accentCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get accentCyan;

  /// No description provided for @displaySizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scales the whole app. The terminal font has its own size.'**
  String get displaySizeSubtitle;

  /// No description provided for @stopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get stopped;

  /// No description provided for @displaySizeSetting.
  ///
  /// In en, this message translates to:
  /// **'Display size'**
  String get displaySizeSetting;

  /// No description provided for @terminalFontSizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'8 to 28. You can also pinch the terminal to zoom.'**
  String get terminalFontSizeSubtitle;

  /// No description provided for @terminalThemeApp.
  ///
  /// In en, this message translates to:
  /// **'App theme'**
  String get terminalThemeApp;

  /// No description provided for @running.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get running;

  /// No description provided for @reduceTransparencySetting.
  ///
  /// In en, this message translates to:
  /// **'Reduce transparency'**
  String get reduceTransparencySetting;

  /// No description provided for @ubuntuPromptSetting.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu-style prompt'**
  String get ubuntuPromptSetting;

  /// No description provided for @terminalThemeBlack.
  ///
  /// In en, this message translates to:
  /// **'Terminal (black)'**
  String get terminalThemeBlack;

  /// No description provided for @appLockReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock Termiux'**
  String get appLockReason;

  /// No description provided for @terminalFontSizeSetting.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get terminalFontSizeSetting;

  /// No description provided for @terminalThemeUbuntu.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu (aubergine)'**
  String get terminalThemeUbuntu;

  /// No description provided for @terminalFontSizeValue.
  ///
  /// In en, this message translates to:
  /// **'{size} pt'**
  String terminalFontSizeValue(String size);

  /// No description provided for @terminalThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get terminalThemeDark;

  /// No description provided for @shutdown.
  ///
  /// In en, this message translates to:
  /// **'Shutdown'**
  String get shutdown;

  /// No description provided for @terminalScrollbackSetting.
  ///
  /// In en, this message translates to:
  /// **'Scrollback'**
  String get terminalScrollbackSetting;

  /// No description provided for @hideInRecents.
  ///
  /// In en, this message translates to:
  /// **'Hide content in recent apps'**
  String get hideInRecents;

  /// No description provided for @hideInRecentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blanks the app preview in the recent apps list and blocks screenshots.'**
  String get hideInRecentsSubtitle;

  /// No description provided for @displaySizeValue.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String displaySizeValue(String percent);

  /// No description provided for @appLockTimeout.
  ///
  /// In en, this message translates to:
  /// **'Lock after'**
  String get appLockTimeout;

  /// No description provided for @accentCrimson.
  ///
  /// In en, this message translates to:
  /// **'Crimson red'**
  String get accentCrimson;

  /// No description provided for @brightBoldSetting.
  ///
  /// In en, this message translates to:
  /// **'Bright bold colours'**
  String get brightBoldSetting;

  /// No description provided for @ubuntuPromptSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Green user@host prompt and coloured ls/grep in node, container and VM serial shells, set when the first shell prompt appears. For the session only; nothing is changed on the server. Serial consoles also get the window size.'**
  String get ubuntuPromptSettingSubtitle;

  /// No description provided for @brightBoldSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Draw bold text in the bright variant of the 8 basic colours, like xterm and most SSH clients.'**
  String get brightBoldSettingSubtitle;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Termiux'**
  String get appTitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

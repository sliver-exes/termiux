import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';

/// Holds the app lock and privacy settings and talks to local_auth and the
/// small "termiux/privacy" channel. Everything stays on this device.
class AppLockController extends ChangeNotifier {
  AppLockController({
    AppSettingsRepository? settings,
    LocalAuthentication? auth,
    MethodChannel? privacyChannel,
  }) : _settings = settings ?? AppSettingsRepository.instance,
       _auth = auth ?? LocalAuthentication(),
       _privacy = privacyChannel ?? const MethodChannel('termiux/privacy');

  static final AppLockController instance = AppLockController();

  final AppSettingsRepository _settings;
  final LocalAuthentication _auth;
  final MethodChannel _privacy;

  bool loaded = false;
  bool enabled = false;
  bool hideInRecents = false;
  AppLockTimeout timeout = AppLockTimeout.immediately;

  Future<void> load() async {
    try {
      enabled = await _settings.getAppLockEnabled();
      timeout = await _settings.getAppLockTimeout();
      hideInRecents = await _settings.getHideInRecents();
    } on Object {
      // Keep the defaults (lock off).
    }
    loaded = true;
    await _applySecureFlag();
    notifyListeners();
  }

  /// Whether the device has a PIN, pattern, password or biometrics set up.
  Future<bool> isAuthAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  /// Prompts for device credentials (biometrics or PIN/pattern/password).
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }

  /// Turns the lock on only after the user proves they can authenticate.
  /// Returns false (and leaves it off) when that is not possible.
  Future<bool> enable(String reason) async {
    if (!await isAuthAvailable() || !await authenticate(reason)) {
      return false;
    }
    enabled = true;
    await _settings.setAppLockEnabled(true);
    notifyListeners();
    return true;
  }

  Future<void> disable() async {
    enabled = false;
    await _settings.setAppLockEnabled(false);
    notifyListeners();
  }

  Future<void> setTimeout(AppLockTimeout value) async {
    timeout = value;
    await _settings.setAppLockTimeout(value);
    notifyListeners();
  }

  Future<void> setHideInRecents(bool value) async {
    hideInRecents = value;
    await _settings.setHideInRecents(value);
    await _applySecureFlag();
    notifyListeners();
  }

  Future<void> _applySecureFlag() async {
    try {
      await _privacy.invokeMethod<void>('setSecure', {'secure': hideInRecents});
    } on MissingPluginException {
      // Not running on Android (tests).
    } on PlatformException {
      // Best effort.
    }
  }
}

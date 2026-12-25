import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/app_gate.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/theme/platform_dynamic_color.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/lock/app_lock_gate.dart';
import 'package:termiux/view/settings/restore_backups_screen.dart';

/// App root. Structure follows PVE Manager's app widget (MIT, Canary233):
/// live look settings from [AppPreferences], Material You colours, the
/// display-size text scale and the app lock gate around everything.
class TermiuxApp extends StatefulWidget {
  const TermiuxApp({super.key, this.restoreOnStart = false});

  /// Opens the backup list on top of the first screen (after the vault key
  /// was lost and the person chose to restore).
  final bool restoreOnStart;

  @override
  State<TermiuxApp> createState() => _TermiuxAppState();
}

class _TermiuxAppState extends State<TermiuxApp> {
  final _navigator = GlobalKey<NavigatorState>();
  ColorScheme? _lightDynamic;
  ColorScheme? _darkDynamic;

  // Building a theme runs ColorScheme.fromSeed and makes a new ThemeData, so
  // it is only rebuilt when the accent, the dynamic colours or the transparency
  // setting change; other preference changes then leave every Theme dependent
  // alone.
  (Object?, ColorScheme?, bool)? _lightKey;
  (Object?, ColorScheme?, bool)? _darkKey;
  ThemeData? _lightTheme;
  ThemeData? _darkTheme;

  @override
  void initState() {
    super.initState();
    unawaited(AppPreferences.instance.load());
    AppPreferences.instance.addListener(_onPrefs);
    unawaited(_loadDynamicColors());
    if (widget.restoreOnStart) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_openRestore()),
      );
    }
  }

  Future<void> _openRestore() async {
    final backup = Services.instance.backup;
    if (backup == null) {
      return;
    }
    await Services.instance.ready;
    if (!mounted) {
      return;
    }
    unawaited(
      _navigator.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => RestoreBackupsScreen(service: backup),
        ),
      ),
    );
  }

  void _onPrefs() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadDynamicColors() async {
    final schemes = await loadPlatformColorSchemes();
    if (!mounted || schemes == null) {
      return;
    }
    setState(() {
      _lightDynamic = schemes.light;
      _darkDynamic = schemes.dark;
    });
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_onPrefs);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferences.instance;
    final lightKey = (prefs.accent, _lightDynamic, prefs.reduceTransparency);
    final darkKey = (prefs.accent, _darkDynamic, prefs.reduceTransparency);
    if (_lightTheme == null || _lightKey != lightKey) {
      _lightKey = lightKey;
      _lightTheme = buildTermiusTheme(
        brightness: Brightness.light,
        accent: prefs.accent,
        dynamicScheme: _lightDynamic,
        reduceTransparency: prefs.reduceTransparency,
      );
    }
    if (_darkTheme == null || _darkKey != darkKey) {
      _darkKey = darkKey;
      _darkTheme = buildTermiusTheme(
        brightness: Brightness.dark,
        accent: prefs.accent,
        dynamicScheme: _darkDynamic,
        reduceTransparency: prefs.reduceTransparency,
      );
    }

    return MaterialApp(
      navigatorKey: _navigator,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        // "Display size": scales every Text. The terminal view opts out with
        // its own textScaler, so its font size is independent.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(
              media.textScaler.scale(1) * AppPreferences.instance.displayScale,
            ),
          ),
          child: AppLockGate(
            controller: AppLockController.instance,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      theme: _lightTheme,
      darkTheme: _darkTheme,
      home: const AppGate(),
    );
  }
}

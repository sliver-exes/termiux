import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/app_gate.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/theme/platform_dynamic_color.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/ui/accent_choice.dart';
import 'package:termiux/ui/theme.dart';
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

  // Building a theme makes a new ThemeData, so it is only rebuilt when the
  // accent or the dynamic colours change; other
  // preference changes then leave every Theme dependent alone. The root only
  // rebuilds when [_look] changes: every other pref is read by the screens
  // that show it.
  AccentChoice _look = AppPreferences.instance.accent;
  (Object?, ColorScheme?)? _lightKey;
  (Object?, ColorScheme?)? _darkKey;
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
    final prefs = AppPreferences.instance;
    final look = prefs.accent;
    if (mounted && look != _look) {
      setState(() => _look = look);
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
    final accent = _look;
    final lightKey = (accent, _lightDynamic);
    final darkKey = (accent, _darkDynamic);
    if (_lightTheme == null || _lightKey != lightKey) {
      _lightKey = lightKey;
      _lightTheme = buildAppTheme(
        brightness: Brightness.light,
        accent: accent,
        dynamicScheme: _lightDynamic,
      );
    }
    if (_darkTheme == null || _darkKey != darkKey) {
      _darkKey = darkKey;
      _darkTheme = buildAppTheme(
        brightness: Brightness.dark,
        accent: accent,
        dynamicScheme: _darkDynamic,
      );
    }

    return MaterialApp(
      navigatorKey: _navigator,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => _DisplayScale(
        child: AppLockGate(
          controller: AppLockController.instance,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      theme: _lightTheme,
      darkTheme: _darkTheme,
      home: const AppGate(),
    );
  }
}

/// "Display size": scales every Text. The terminal view opts out with its own
/// textScaler, so its font size is independent. This leaf is the only widget
/// that listens to the scale and to media changes; its [child] is the same
/// widget instance on every rebuild, so the lock gate and the navigator below
/// are not rebuilt by either.
class _DisplayScale extends StatefulWidget {
  const _DisplayScale({required this.child});

  final Widget child;

  @override
  State<_DisplayScale> createState() => _DisplayScaleState();
}

class _DisplayScaleState extends State<_DisplayScale> {
  double _scale = AppPreferences.instance.displayScale;

  @override
  void initState() {
    super.initState();
    AppPreferences.instance.addListener(_onPrefs);
  }

  void _onPrefs() {
    final next = AppPreferences.instance.displayScale;
    if (mounted && next != _scale) {
      setState(() => _scale = next);
    }
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_onPrefs);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: TextScaler.linear(media.textScaler.scale(1) * _scale),
      ),
      child: widget.child,
    );
  }
}

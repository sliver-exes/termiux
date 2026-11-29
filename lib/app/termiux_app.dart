import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/theme/platform_dynamic_color.dart';
import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/lock/app_lock_gate.dart';

/// App root. Structure follows PVE Manager's app widget (MIT, Canary233):
/// live look settings from [AppPreferences], Material You colours, the
/// display-size text scale and the app lock gate around everything.
class TermiuxApp extends StatefulWidget {
  const TermiuxApp({super.key});

  @override
  State<TermiuxApp> createState() => _TermiuxAppState();
}

class _TermiuxAppState extends State<TermiuxApp> {
  ColorScheme? _lightDynamic;
  ColorScheme? _darkDynamic;

  @override
  void initState() {
    super.initState();
    unawaited(AppPreferences.instance.load());
    AppPreferences.instance.addListener(_onPrefs);
    unawaited(_loadDynamicColors());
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
    ThemeData themeFor(Brightness brightness, ColorScheme? dynamicScheme) =>
        buildGlassTheme(
          brightness: brightness,
          accent: prefs.accent,
          reduceTransparency: prefs.reduceTransparency,
          dynamicScheme: dynamicScheme,
        );

    return MaterialApp(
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
      theme: themeFor(Brightness.light, _lightDynamic),
      darkTheme: themeFor(Brightness.dark, _darkDynamic),
      home: const HomeScreen(),
    );
  }
}

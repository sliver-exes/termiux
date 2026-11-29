import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_page_transitions.dart';

/// Accent colour choices. [dynamic] uses Material You when the device has it.
enum AccentChoice {
  crimson(Color(0xffdc143c)),
  cyan(Color(0xff22d3ee)),
  purple(Color(0xff9b6bff)),
  green(Color(0xff34d399)),
  dynamic(Color(0xffdc143c));

  const AccentChoice(this.color);

  final Color color;

  static const defaultChoice = AccentChoice.crimson;

  static AccentChoice fromName(String? name) {
    for (final a in values) {
      if (a.name == name) {
        return a;
      }
    }
    return defaultChoice;
  }
}

/// Colours and switches shared by every glass widget. Lives in the theme as an
/// extension; [GlassContext.glass] falls back to sensible values when a plain
/// `MaterialApp` (for example in a test) has none.
@immutable
class GlassTokens extends ThemeExtension<GlassTokens> {
  const GlassTokens({
    required this.brightness,
    required this.accent,
    required this.reduceTransparency,
  });

  final Brightness brightness;
  final Color accent;

  /// Replaces blur and translucency with solid tinted surfaces.
  final bool reduceTransparency;

  bool get dark => brightness == Brightness.dark;

  // Background gradient.
  Color get bgTop => dark ? const Color(0xff07080c) : const Color(0xfff4f5f9);
  Color get bgBottom =>
      dark ? const Color(0xff0f1118) : const Color(0xffe3e6ee);

  /// Frosted card fill: about 7% white (dark) or 60% white (light).
  Color get cardFill => reduceTransparency
      ? Color.alphaBlend(
          accent.withValues(alpha: 0.05),
          dark ? const Color(0xff181b23) : const Color(0xfffbfbfd),
        )
      : (dark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.62));

  Color get cardBorder => dark
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.white.withValues(alpha: 0.85);

  Color get cardHighlight => Colors.white.withValues(alpha: dark ? 0.08 : 0.5);

  Color get shadow => Colors.black.withValues(alpha: dark ? 0.35 : 0.08);

  /// Translucent chrome (bars, sheets, dialogs) on top of a real blur, or
  /// solid when transparency is reduced.
  Color get chromeFill => reduceTransparency
      ? (dark ? const Color(0xff13151c) : const Color(0xfff6f7fa))
      : (dark
            ? const Color(0xff0d0f15).withValues(alpha: 0.62)
            : Colors.white.withValues(alpha: 0.66));

  double get blurSigma => 24;

  @override
  GlassTokens copyWith({
    Brightness? brightness,
    Color? accent,
    bool? reduceTransparency,
  }) => GlassTokens(
    brightness: brightness ?? this.brightness,
    accent: accent ?? this.accent,
    reduceTransparency: reduceTransparency ?? this.reduceTransparency,
  );

  @override
  GlassTokens lerp(ThemeExtension<GlassTokens>? other, double t) {
    if (other is! GlassTokens) {
      return this;
    }
    return GlassTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      reduceTransparency: t < 0.5
          ? reduceTransparency
          : other.reduceTransparency,
    );
  }
}

extension GlassContext on BuildContext {
  GlassTokens get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassTokens>() ??
        GlassTokens(
          brightness: theme.brightness,
          accent: theme.colorScheme.primary,
          reduceTransparency: false,
        );
  }
}

/// Builds the app theme: Material 3 underneath, glass on top.
ThemeData buildGlassTheme({
  required Brightness brightness,
  required AccentChoice accent,
  required bool reduceTransparency,
  ColorScheme? dynamicScheme,
}) {
  final dark = brightness == Brightness.dark;
  final base = (accent == AccentChoice.dynamic && dynamicScheme != null)
      ? dynamicScheme
      : ColorScheme.fromSeed(
          seedColor: accent.color,
          brightness: brightness,
        ).copyWith(
          primary: dark ? accent.color : _deepen(accent.color),
          onPrimary: dark ? Colors.black : Colors.white,
        );
  final accentColor = base.primary;
  final scheme = base.copyWith(
    surface: dark ? const Color(0xff0b0d12) : const Color(0xffeef0f5),
    surfaceContainerLowest: dark
        ? const Color(0xff090a0f)
        : const Color(0xfff8f9fc),
    surfaceContainerLow: dark
        ? const Color(0xff10121a)
        : const Color(0xfff2f4f8),
    surfaceContainer: dark ? const Color(0xff161922) : const Color(0xffeceff4),
    surfaceContainerHigh: dark
        ? const Color(0xff1c202a)
        : const Color(0xffe6e9f0),
    surfaceContainerHighest: dark
        ? const Color(0xff232834)
        : const Color(0xffdfe3eb),
    outlineVariant: dark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.10),
  );

  final tokens = GlassTokens(
    brightness: brightness,
    accent: accentColor,
    reduceTransparency: reduceTransparency,
  );
  const radius = BorderRadius.all(Radius.circular(20));

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    extensions: [tokens],
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: scheme.surfaceContainer,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: GlassPageTransitionsBuilder(),
        TargetPlatform.iOS: GlassPageTransitionsBuilder(),
        TargetPlatform.linux: GlassPageTransitionsBuilder(),
        TargetPlatform.macOS: GlassPageTransitionsBuilder(),
        TargetPlatform.windows: GlassPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: tokens.cardFill,
      surfaceTintColor: Colors.transparent,
      shadowColor: tokens.shadow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: tokens.cardBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.chromeFill,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: tokens.cardBorder),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xff171a23) : const Color(0xfffbfbfd),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.cardBorder),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xff222633) : const Color(0xff2b2f3a),
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(
      color: dark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.08),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark
          ? Colors.white.withValues(alpha: 0.05)
          : Colors.white.withValues(alpha: 0.6),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tokens.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tokens.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accentColor, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: accentColor.withValues(alpha: 0.22),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: tokens.cardBorder),
      ),
      backgroundColor: Colors.transparent,
    ),
    listTileTheme: const ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
  );
}

Color _deepen(Color c) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness * 0.78).clamp(0.0, 1.0)).toColor();
}

import 'package:flutter/material.dart';

import 'package:termiux/ui/accent_choice.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/transitions.dart';

/// Builds the B theme for one [brightness] and [accent]. Material 3 stays
/// underneath; B is applied through the component themes. Never call this in
/// a `build` method: use [BThemeCache].
ThemeData buildBTheme({
  required Brightness brightness,
  Color accent = AppAccent.color,
}) {
  final b = BColors.of(brightness, accent);
  final p = b.p;
  final dark = b.dark;
  final status = StatusColors(ok: p.ok, warn: p.warn, bad: p.bad, idle: p.fg2);
  final chart = ChartColors(
    series1: AppAccent.chart1,
    series2: AppAccent.chart2,
    track: p.track,
  );
  final scheme = ColorScheme(
    brightness: brightness,
    primary: b.accentFill,
    onPrimary: b.accentInk,
    primaryContainer: Color.alphaBlend(b.accentSoft, p.bg),
    onPrimaryContainer: b.accentText,
    secondary: p.fg2,
    onSecondary: p.bg,
    secondaryContainer: p.surf2,
    onSecondaryContainer: p.fg,
    tertiary: p.fg2,
    onTertiary: p.bg,
    error: p.bad,
    onError: dark ? p.bg : Colors.white,
    surface: p.bg,
    onSurface: p.fg,
    onSurfaceVariant: p.fg2,
    surfaceDim: p.bg,
    surfaceBright: p.surf2,
    surfaceContainerLowest: p.bg,
    surfaceContainerLow: p.surf,
    surfaceContainer: p.surf,
    surfaceContainerHigh: p.surf,
    surfaceContainerHighest: p.surf2,
    outline: p.fg3,
    outlineVariant: p.line,
    shadow: Colors.transparent,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
    inverseSurface: p.fg,
    onInverseSurface: p.bg,
    inversePrimary: b.accentFill,
  );

  const sans = AppFont.sans;
  const mono = AppFont.mono;
  final base = ThemeData(
    useMaterial3: true,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: sans,
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: bPageTransitions,
  );
  final applied = base.textTheme.apply(
    bodyColor: p.fg,
    displayColor: p.fg,
    fontFamily: sans,
  );
  TextStyle? s(
    TextStyle? t,
    double size,
    double height,
    FontWeight w, [
    double ls = 0,
  ]) => t?.copyWith(
    fontSize: size,
    height: height / size,
    fontWeight: w,
    letterSpacing: ls,
  );
  final text = applied.copyWith(
    headlineMedium: s(applied.headlineMedium, 24, 28, FontWeight.w600, -0.48),
    headlineSmall: s(applied.headlineSmall, 20, 24, FontWeight.w600, -0.3),
    titleLarge: s(applied.titleLarge, 17, 22, FontWeight.w600),
    titleMedium: s(applied.titleMedium, 14.5, 20, FontWeight.w600),
    titleSmall: s(applied.titleSmall, 13.5, 19, FontWeight.w600),
    bodyLarge: s(applied.bodyLarge, 14.5, 20, FontWeight.w400),
    bodyMedium: s(applied.bodyMedium, 13.5, 19, FontWeight.w400),
    bodySmall: s(applied.bodySmall, 12, 16, FontWeight.w400),
    labelLarge: s(applied.labelLarge, 14, 18, FontWeight.w600),
    labelMedium: s(applied.labelMedium, 12.5, 16, FontWeight.w500),
    labelSmall: s(
      applied.labelSmall,
      11,
      14,
      FontWeight.w600,
      0.44,
    )?.copyWith(fontFamily: mono),
  );

  TextStyle label() => const TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );
  const noSplash = NoSplash.splashFactory;
  final buttonBox = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, AppSize.button)),
    tapTargetSize: MaterialTapTargetSize.padded,
    // Standard density so the 48 dp hit area is kept (compact shrinks it).
    visualDensity: VisualDensity.standard,
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    ),
    textStyle: WidgetStatePropertyAll(label()),
    splashFactory: noSplash,
    overlayColor: WidgetStatePropertyAll(p.surf2.withValues(alpha: 0.6)),
    elevation: const WidgetStatePropertyAll(0),
  );

  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    highlightColor: p.surf2,
    splashColor: Colors.transparent,
    hoverColor: p.surf2,
    dividerColor: p.line,
    hintColor: p.fg3,
    extensions: [b, status, chart],
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.fg,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 48,
      titleTextStyle: text.titleLarge?.copyWith(color: p.fg),
    ),
    cardTheme: CardThemeData(
      color: p.surf,
      elevation: 0,
      margin: EdgeInsets.zero,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        side: BorderSide(color: p.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: p.fg2,
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
      minTileHeight: 48,
      minVerticalPadding: AppSpace.rowV,
      titleTextStyle: text.titleMedium?.copyWith(color: p.fg),
      subtitleTextStyle: text.bodyMedium?.copyWith(color: p.fg3Text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      labelStyle: TextStyle(color: p.fg2),
      floatingLabelStyle: TextStyle(color: b.accentText),
      hintStyle: TextStyle(color: p.fg3Text),
      // Control boundaries need 3:1 (WCAG 1.4.11): fg3, not the hairline.
      border: _outline(p.fg3),
      enabledBorder: _outline(p.fg3),
      disabledBorder: _outline(p.line),
      focusedBorder: _outline(b.accentText, 1.5),
      errorBorder: _outline(p.bad),
      focusedErrorBorder: _outline(p.bad, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.fg,
        foregroundColor: p.bg,
      ).merge(buttonBox),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.fg,
        side: BorderSide(color: p.fg3),
      ).merge(buttonBox),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: b.accentText,
      ).merge(buttonBox),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: p.fg2,
        splashFactory: noSplash,
        highlightColor: p.surf2,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.fg,
      foregroundColor: p.bg,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.fab),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: AppSize.navBar,
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (st) => TextStyle(
          fontFamily: mono,
          fontSize: 10.5,
          height: 1.3,
          letterSpacing: 0.21,
          fontWeight: FontWeight.w500,
          color: st.contains(WidgetState.selected) ? p.fg : p.fg2,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (st) => IconThemeData(
          size: 22,
          color: st.contains(WidgetState.selected) ? p.fg : p.fg2,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.bg,
      indicatorColor: p.surf2,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surf,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: p.fg3,
      modalBarrierColor: Colors.black.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        side: BorderSide(color: p.line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surf,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: BorderSide(color: p.line),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surf,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        side: BorderSide(color: p.line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.fg,
      elevation: 0,
      contentTextStyle: TextStyle(color: p.bg, fontFamily: sans),
      actionTextColor: p.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      side: BorderSide(color: p.fg3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      labelStyle: label().copyWith(color: p.fg),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) {
        if (st.contains(WidgetState.disabled)) {
          return p.fg3.withValues(alpha: 0.6);
        }
        return st.contains(WidgetState.selected) ? b.accentInk : p.fg2;
      }),
      trackColor: WidgetStateProperty.resolveWith((st) {
        if (st.contains(WidgetState.disabled)) {
          return st.contains(WidgetState.selected)
              ? p.fg3.withValues(alpha: 0.3)
              : p.track.withValues(alpha: 0.5);
        }
        return st.contains(WidgetState.selected) ? b.accentFill : p.track;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((st) {
        if (st.contains(WidgetState.disabled)) {
          return p.line;
        }
        return st.contains(WidgetState.selected) ? Colors.transparent : p.line;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((st) {
        if (st.contains(WidgetState.disabled)) {
          return st.contains(WidgetState.selected)
              ? p.fg3.withValues(alpha: 0.4)
              : null;
        }
        return st.contains(WidgetState.selected) ? b.accentFill : null;
      }),
      checkColor: WidgetStatePropertyAll(b.accentInk),
      side: WidgetStateBorderSide.resolveWith((st) {
        if (st.contains(WidgetState.disabled)) {
          return BorderSide(color: p.line, width: 1.5);
        }
        return BorderSide(color: p.fg3, width: 1.5);
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: b.accentFill,
      inactiveTrackColor: p.track,
      thumbColor: b.accentFill,
      disabledActiveTrackColor: p.fg3.withValues(alpha: 0.5),
      disabledInactiveTrackColor: p.track.withValues(alpha: 0.5),
      disabledThumbColor: p.fg3.withValues(alpha: 0.6),
      overlayColor: Colors.transparent,
      trackHeight: 3,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: b.accentFill,
      linearTrackColor: p.track,
      circularTrackColor: p.track,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.fg,
      unselectedLabelColor: p.fg2,
      indicatorColor: b.accent,
      dividerColor: p.line,
      labelStyle: const TextStyle(
        fontFamily: mono,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelStyle: const TextStyle(
        fontFamily: mono,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      overlayColor: WidgetStatePropertyAll(p.surf2),
      splashFactory: noSplash,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        textStyle: label(),
        minimumSize: const Size(0, AppSize.button),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        side: BorderSide(color: p.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        foregroundColor: p.fg2,
        selectedBackgroundColor: p.surf2,
        selectedForegroundColor: p.fg,
      ),
    ),
  );
}

OutlineInputBorder _outline(Color color, [double width = 1]) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.input),
      borderSide: BorderSide(color: color, width: width),
    );

/// Holds one [ThemeData] per (brightness, accent). A theme is built the first
/// time a key is asked for and returned identically after that, so a
/// preference change that does not touch the key never rebuilds a Theme
/// dependent.
class BThemeCache {
  BThemeCache({ThemeData Function(Brightness, Color)? builder})
    : _builder = builder ?? ((br, a) => buildBTheme(brightness: br, accent: a));

  final ThemeData Function(Brightness, Color) _builder;
  final _cache = <(Brightness, Color), ThemeData>{};

  ThemeData of(Brightness brightness, Color accent) => _cache.putIfAbsent((
    brightness,
    accent,
  ), () => _builder(brightness, accent));
}

final _appThemes = BThemeCache();

/// The app theme for [accent]: the B theme of [brightness], with Material You
/// substituting only the accent when [accent] is [AccentChoice.dynamic] and the
/// device supplied a [dynamicScheme]. The expensive base is cached per
/// (brightness, accent colour); callers still keep the result (see TermiuxApp).
ThemeData buildAppTheme({
  required Brightness brightness,
  AccentChoice accent = AccentChoice.defaultChoice,
  ColorScheme? dynamicScheme,
}) {
  final color = accent == AccentChoice.dynamic && dynamicScheme != null
      ? dynamicScheme.primary
      : accent.color;
  return _appThemes.of(brightness, color);
}

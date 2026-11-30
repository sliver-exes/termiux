import 'package:flutter/material.dart';
import 'package:termiux/core/ui/glass_page_transitions.dart';

import 'package:termiux/core/ui/glass_tokens.dart';

/// Design tokens: spacing, radii and sizes of the Termius-style shell (dp).
class Tx {
  const Tx._();

  // Palette (UX-SPEC section 6).
  static const white = Color(0xffffffff);
  static const darkGrey1 = Color(0xff141729);
  static const darkGrey2 = Color(0xff1d2033);
  static const darkGrey3 = Color(0xff282b3d);
  static const darkGrey4 = Color(0xff32364a);
  static const darkGrey6 = Color(0xff7a7e94);
  static const darkGrey7 = Color(0xff9498ab);
  // Light muted/hint are the Termius greys darkened to AA (4.5:1 text, 3:1 hint).
  static const lightGrey1 = Color(0xff576a72);
  static const lightGrey3 = Color(0xff7a8b92);
  static const lightGrey4 = Color(0xffd5dde0);
  static const lightGrey5 = Color(0xffe6ebed);
  static const lightGrey6 = Color(0xffedf1f2);
  static const lightGrey7 = Color(0xfff7f9fa);
  static const blue = Color(0xff2091f6);
  static const blueLight = Color(0xff58adf8);
  static const fabLight = Color(0xffc1dff9);
  static const tileBlue = Color(0xff004878);
  static const green = Color(0xff21b568);
  static const red = Color(0xfff25e61);
  // Welcome-screen backdrop (always dark).
  static const splashNavy = Color(0xff050b1d);
  static const splashNavy2 = Color(0xff0b172b);
  static const amber = Color(0xffffb020);

  // Status colours that reach AA (4.5:1) on the light card surfaces.
  static const greenOnLight = Color(0xff147a45);
  static const redOnLight = Color(0xffc4272b);
  static const amberOnLight = Color(0xff8f5f00);

  // Fills one step off the page/card for chips, search bars and buttons.
  static const chipLight = Color(0xffe3e8ea);
  static const chipLightPressed = Color(0xffdce2e4);
  static const formHintLight = Color(0xff7a8b92);

  // Radii.
  static const radiusSmall = 8.0;
  static const radiusMedium = 10.0;
  static const radiusTile = 16.0;
  static const radiusRow = 16.0;
  static const radiusCard = 20.0;
  static const radiusSheet = 28.0;
  static const radiusPill = 1000.0;

  // Spacing.
  // Spacing scale (dp): 4 / 8 / 12 / 16.
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const gutter = 10.0;
  static const rowHeight = 56.0;
  static const sidebarWidth = 220.0;

  /// Width from which the shell switches from bottom navigation to a sidebar.
  static const sidebarBreakpoint = 900.0;
}

/// Colours that Material's [ColorScheme] has no slot for. Read with
/// `context.tx`.
@immutable
class TxColors extends ThemeExtension<TxColors> {
  const TxColors({
    required this.bg,
    required this.card,
    required this.chip,
    required this.text,
    required this.muted,
    required this.hint,
    required this.border,
    required this.tile,
    required this.tileFg,
    required this.fab,
    required this.fabFg,
    required this.accent,
    required this.success,
    required this.warn,
    required this.danger,
    required this.onAccent,
    required this.accentText,
    required this.accentStrong,
    required this.surfaceVariant,
    required this.statusStopped,
  });

  final Color bg;
  final Color card;
  final Color chip;
  final Color text;
  final Color muted;
  final Color hint;
  final Color border;
  final Color tile;
  final Color tileFg;
  final Color fab;
  final Color fabFg;
  final Color accent;
  final Color success;
  final Color warn;
  final Color danger;

  /// Text/icons drawn on a solid [accentStrong] fill.
  final Color onAccent;

  /// The accent as text or an icon on [bg]/[card]/[chip] (>= 4.5:1).
  final Color accentText;

  /// The accent as a solid fill under [onAccent] text (>= 4.5:1).
  final Color accentStrong;

  /// Pill/button fill one step above [card] (search bar, small buttons).
  final Color surfaceVariant;

  /// Neutral "stopped / idle" status colour.
  final Color statusStopped;

  /// Tinted fill for a notice of [tone] over a card.
  Color toneFill(Color tone) => tone.withValues(alpha: 0.14);

  static Color _ensure(Color c, Color bg, {required bool darken}) {
    double ratio(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      final hi = l1 > l2 ? l1 : l2;
      final lo = l1 > l2 ? l2 : l1;
      return (hi + 0.05) / (lo + 0.05);
    }

    var hsl = HSLColor.fromColor(c);
    var out = c;
    for (var i = 0; i < 40 && ratio(out, bg) < 4.6; i++) {
      final l = (hsl.lightness + (darken ? -0.02 : 0.02)).clamp(0.0, 1.0);
      hsl = hsl.withLightness(l);
      out = hsl.toColor();
    }
    return out;
  }

  static TxColors light(Color accent) => TxColors(
    bg: Tx.lightGrey6,
    card: Colors.white,
    chip: Tx.lightGrey5,
    text: Tx.darkGrey1,
    muted: Tx.lightGrey1,
    hint: Tx.lightGrey3,
    border: Tx.lightGrey4,
    tile: Tx.tileBlue,
    tileFg: Colors.white,
    fab: Tx.fabLight,
    fabFg: Tx.darkGrey1,
    accent: accent,
    success: Tx.greenOnLight,
    warn: Tx.amberOnLight,
    danger: Tx.redOnLight,
    onAccent: Colors.white,
    accentText: _ensure(accent, Tx.lightGrey5, darken: true),
    accentStrong: _ensure(accent, Colors.white, darken: true),
    surfaceVariant: Tx.chipLight,
    statusStopped: Tx.lightGrey1,
  );

  static TxColors dark(Color accent) => TxColors(
    bg: Tx.darkGrey1,
    card: Tx.darkGrey2,
    chip: Tx.darkGrey3,
    text: const Color(0xfff4f6fa),
    muted: Tx.darkGrey7,
    hint: Tx.darkGrey6,
    border: Tx.darkGrey3,
    tile: const Color(0xff0a5a94),
    tileFg: Colors.white,
    fab: const Color(0xff2a4e75),
    fabFg: Colors.white,
    accent: accent,
    success: Tx.green,
    warn: Tx.amber,
    danger: Tx.red,
    onAccent: Colors.white,
    accentText: _ensure(accent, Tx.darkGrey3, darken: false),
    accentStrong: _ensure(accent, Colors.white, darken: true),
    surfaceVariant: Tx.darkGrey3,
    statusStopped: Tx.darkGrey7,
  );

  @override
  TxColors copyWith({Color? accent}) => TxColors(
    bg: bg,
    card: card,
    chip: chip,
    text: text,
    muted: muted,
    hint: hint,
    border: border,
    tile: tile,
    tileFg: tileFg,
    fab: fab,
    fabFg: fabFg,
    accent: accent ?? this.accent,
    success: success,
    warn: warn,
    danger: danger,
    onAccent: onAccent,
    accentText: accentText,
    accentStrong: accentStrong,
    surfaceVariant: surfaceVariant,
    statusStopped: statusStopped,
  );

  @override
  TxColors lerp(ThemeExtension<TxColors>? other, double t) {
    if (other is! TxColors) {
      return this;
    }
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return TxColors(
      bg: l(bg, other.bg),
      card: l(card, other.card),
      chip: l(chip, other.chip),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      hint: l(hint, other.hint),
      border: l(border, other.border),
      tile: l(tile, other.tile),
      tileFg: l(tileFg, other.tileFg),
      fab: l(fab, other.fab),
      fabFg: l(fabFg, other.fabFg),
      accent: l(accent, other.accent),
      success: l(success, other.success),
      warn: l(warn, other.warn),
      danger: l(danger, other.danger),
      onAccent: l(onAccent, other.onAccent),
      accentText: l(accentText, other.accentText),
      accentStrong: l(accentStrong, other.accentStrong),
      surfaceVariant: l(surfaceVariant, other.surfaceVariant),
      statusStopped: l(statusStopped, other.statusStopped),
    );
  }
}

extension TxContext on BuildContext {
  /// Termius-style colours; plain `MaterialApp`s (tests) fall back to light.
  TxColors get tx {
    final theme = Theme.of(this);
    return theme.extension<TxColors>() ??
        (theme.brightness == Brightness.dark
            ? TxColors.dark(Tx.blue)
            : TxColors.light(Tx.blue));
  }
}

/// The app theme: Material 3 with the Termius-like tokens, light and dark.
ThemeData buildTermiusTheme({
  required Brightness brightness,
  AccentChoice accent = AccentChoice.blue,
  ColorScheme? dynamicScheme,
}) {
  final dark = brightness == Brightness.dark;
  final accentColor = accent == AccentChoice.dynamic && dynamicScheme != null
      ? dynamicScheme.primary
      : accent.color;
  final c = dark ? TxColors.dark(accentColor) : TxColors.light(accentColor);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accentColor,
        brightness: brightness,
      ).copyWith(
        primary: c.accentStrong,
        onPrimary: c.onAccent,
        primaryContainer: c.fab,
        onPrimaryContainer: c.fabFg,
        secondaryContainer: c.fab,
        onSecondaryContainer: c.fabFg,
        surface: c.bg,
        onSurface: c.text,
        onSurfaceVariant: c.muted,
        surfaceContainerLowest: c.chip,
        surfaceContainerLow: c.card,
        surfaceContainer: c.card,
        surfaceContainerHigh: c.card,
        surfaceContainerHighest: c.chip,
        outline: c.hint,
        outlineVariant: c.border,
        error: c.danger,
      );
  const font = 'Inter';
  final base = ThemeData(
    useMaterial3: true,
    visualDensity: VisualDensity.compact,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: font,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: TxFadeThroughBuilder(),
        TargetPlatform.iOS: TxFadeThroughBuilder(),
        TargetPlatform.linux: TxFadeThroughBuilder(),
        TargetPlatform.macOS: TxFadeThroughBuilder(),
        TargetPlatform.windows: TxFadeThroughBuilder(),
      },
    ),
  );
  TextStyle? flat(TextStyle? s, {double? size, FontWeight? weight}) =>
      s?.copyWith(height: 1.21, fontSize: size, fontWeight: weight);
  final applied = base.textTheme.apply(
    bodyColor: c.text,
    displayColor: c.text,
    fontFamily: font,
  );
  // Termius text boxes are the font's natural height: 15 sp = 18.3 dp,
  // 14 sp = 17.5 dp, 13 sp = 15.6 dp.
  final text = applied.copyWith(
    displayLarge: flat(applied.displayLarge),
    displayMedium: flat(applied.displayMedium),
    displaySmall: flat(applied.displaySmall),
    headlineLarge: flat(applied.headlineLarge),
    headlineMedium: flat(applied.headlineMedium),
    headlineSmall: flat(applied.headlineSmall),
    titleLarge: flat(applied.titleLarge, size: 18.5),
    titleMedium: flat(applied.titleMedium, size: 15),
    titleSmall: flat(applied.titleSmall, size: 14),
    bodyLarge: flat(applied.bodyLarge, size: 15),
    bodyMedium: flat(applied.bodyMedium, size: 13),
    bodySmall: flat(applied.bodySmall, size: 12),
    labelLarge: flat(applied.labelLarge, size: 14),
    labelMedium: flat(applied.labelMedium, size: 12.5),
    labelSmall: flat(applied.labelSmall, size: 11),
  );
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    extensions: [
      c,
      GlassTokens(
        brightness: brightness,
        accent: accentColor,
        reduceTransparency: true,
      ),
    ],
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      actionsPadding: const EdgeInsets.only(right: 3.8),
      toolbarHeight: 48,
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 18.5,
        height: 1.21,
        fontWeight: FontWeight.w700,
        color: c.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tx.radiusCard),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: c.muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: 48,
      minVerticalPadding: 14,
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 15,
        height: 1.21,
        fontWeight: FontWeight.w400,
        color: c.text,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 13,
        height: 1.21,
        color: c.muted,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      labelStyle: TextStyle(color: c.muted),
      floatingLabelStyle: TextStyle(color: c.accentText),
      hintStyle: TextStyle(color: c.hint),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.border, width: 1.5),
      ),
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: accentColor, width: 2),
      ),
      errorBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.danger, width: 1.5),
      ),
      focusedErrorBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: c.danger, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accentStrong,
        foregroundColor: c.onAccent,
      ).merge(_buttonBox(font)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.border),
      ).merge(_buttonBox(font)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accentText,
      ).merge(_buttonBox(font)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.fab,
      foregroundColor: c.fabFg,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tx.radiusTile),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 80,
      backgroundColor: brightness == Brightness.light ? Tx.lightGrey7 : c.card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.fab,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: font,
          fontSize: 12.5,
          height: 1.21,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: c.text,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? c.fabFg : c.muted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: c.card,
      indicatorColor: c.fab,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: brightness == Brightness.light ? Tx.lightGrey7 : c.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: brightness == Brightness.light ? Tx.darkGrey1 : c.hint,
      modalBarrierColor: Colors.black.withValues(alpha: 0.32),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Tx.radiusSheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tx.radiusSheet),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tx.radiusCard),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Tx.darkGrey3,
      contentTextStyle: TextStyle(color: c.onAccent, fontFamily: font),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.chip,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: _label(font).copyWith(color: c.text),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accentColor : c.hint,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accentColor : null,
      ),
      checkColor: const WidgetStatePropertyAll(Colors.white),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        textStyle: _label(font),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        selectedBackgroundColor: c.fab,
        selectedForegroundColor: c.fabFg,
      ),
    ),
  );
}

/// The one label style of every button, segment and chip.
TextStyle _label(String font) => TextStyle(
  fontFamily: font,
  fontSize: 14,
  height: 1.25,
  fontWeight: FontWeight.w600,
);

/// The one button box: 40 dp minimum height, 16 dp side padding, radius 12.
/// A label that does not fit wraps to a second centred line and the button
/// grows taller; the text never shrinks.
ButtonStyle _buttonBox(String font) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, 40)),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  ),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
  textStyle: WidgetStatePropertyAll(_label(font)),
);

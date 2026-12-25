import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/theme.dart';
import 'package:termiux/ui/tokens.dart';

/// Design tokens: spacing, radii and sizes of the Termius-style shell (dp).
class Tx {
  const Tx._();

  // Palette: the B tokens under the names the screens already use. New code
  // reads `context.b` / lib/ui/tokens.dart instead.
  static const white = Color(0xffffffff);
  static const darkGrey1 = Color(0xff0a0a0b); // bg
  static const darkGrey2 = Color(0xff111113); // surf
  static const darkGrey3 = Color(0xff1a1a1d); // surf2
  static const darkGrey6 = Color(0xff6a6a73); // fg3 (hint only)
  static const darkGrey7 = Color(0xffa0a0a9); // fg2
  // Light muted/hint are darkened to AA (4.5:1 text, 3:1 hint).
  static const lightGrey1 = Color(0xff576a72);
  static const lightGrey3 = Color(0xff7a8b92);
  static const lightGrey4 = Color(0xffd5d5da);
  static const lightGrey5 = Color(0xffe0e0e5);
  static const lightGrey6 = Color(0xfff6f6f7);
  static const lightGrey7 = Color(0xffffffff);
  static const blue = AppAccent.color;
  static const blueLight = Color(0xff7ae8bb);
  static const fabLight = Color(0xffd3f5e6);
  static const tileBlue = Color(0xff1a1a1d);
  static const green = Color(0xff46c28a);
  static const red = Color(0xfff0615d);
  // Welcome-screen backdrop (always dark).
  static const splashNavy = Color(0xff0a0a0b);
  static const splashNavy2 = Color(0xff111113);
  static const amber = Color(0xffe5b33a);

  // Status colours that reach AA (4.5:1) on the light card surfaces.
  static const greenOnLight = Color(0xff12794a);
  static const redOnLight = Color(0xffc4272b);
  static const amberOnLight = Color(0xff8a5d00);

  // Fills one step off the page/card for chips, search bars and buttons.
  static const chipLight = Color(0xffeeeef0);
  static const formHintLight = Color(0xff7a7a84);

  // Radii (B: panels 8, rows square, chips 5, sheets 12).
  static const radiusSmall = AppRadius.chip;
  static const radiusMedium = AppRadius.panel;
  static const radiusTile = AppRadius.panel;
  static const radiusRow = AppRadius.row;
  static const radiusCard = AppRadius.panel;
  static const radiusSheet = AppRadius.sheet;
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
/// `context.tx`. A compatibility view over [BColors]: the same tokens under
/// the names the screens already use.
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

  static TxColors _from(BColors b) {
    final fab = Color.alphaBlend(b.accentSoft, b.bg);
    return TxColors(
      bg: b.bg,
      card: b.surf,
      chip: b.surf2,
      text: b.fg,
      muted: b.fg2,
      hint: b.fg3,
      border: b.line,
      tile: b.surf2,
      tileFg: b.fg,
      fab: fab,
      fabFg: ensureContrast(b.accent, fab, darken: !b.dark),
      accent: b.accent,
      success: b.p.ok,
      warn: b.p.warn,
      danger: b.p.bad,
      onAccent: b.accentInk,
      accentText: b.accentText,
      accentStrong: b.accentFill,
      surfaceVariant: b.surf2,
      statusStopped: b.fg2,
    );
  }

  static TxColors light(Color accent) =>
      _from(BColors.of(Brightness.light, accent));

  static TxColors dark(Color accent) =>
      _from(BColors.of(Brightness.dark, accent));

  @override
  TxColors copyWith({Color? accent}) => accent == null
      ? this
      : (bg.computeLuminance() > 0.5 ? light(accent) : dark(accent));

  @override
  TxColors lerp(ThemeExtension<TxColors>? other, double t) =>
      other is TxColors && t >= 0.5 ? other : this;
}

extension TxContext on BuildContext {
  /// Compatibility colours; plain `MaterialApp`s (tests) fall back to the
  /// default accent.
  TxColors get tx {
    final theme = Theme.of(this);
    return theme.extension<TxColors>() ??
        (theme.brightness == Brightness.dark
            ? TxColors.dark(AppAccent.color)
            : TxColors.light(AppAccent.color));
  }
}

final _baseThemes = BThemeCache();

/// The app theme: the B theme plus the [TxColors] and [GlassTokens]
/// compatibility extensions. Callers cache the result (see TermiuxApp); the
/// expensive B base is cached here per (brightness, accent).
ThemeData buildTermiusTheme({
  required Brightness brightness,
  AccentChoice accent = AccentChoice.defaultChoice,
  ColorScheme? dynamicScheme,
  bool reduceTransparency = true,
}) {
  final accentColor = accent == AccentChoice.dynamic && dynamicScheme != null
      ? dynamicScheme.primary
      : accent.color;
  final base = _baseThemes.of(brightness, accentColor);
  final b = base.extension<BColors>()!;
  return base.copyWith(
    extensions: [
      b,
      base.extension<StatusColors>()!,
      base.extension<ChartColors>()!,
      brightness == Brightness.dark
          ? TxColors.dark(accentColor)
          : TxColors.light(accentColor),
      GlassTokens(
        brightness: brightness,
        accent: accentColor,
        reduceTransparency: reduceTransparency,
      ),
    ],
  );
}

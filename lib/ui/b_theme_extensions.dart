import 'package:flutter/material.dart';

import 'package:termiux/ui/tokens.dart';

double _ratio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

/// Moves [c] in lightness until it reaches [min]:1 on [bg].
Color ensureContrast(
  Color c,
  Color bg, {
  required bool darken,
  double min = 4.6,
}) {
  var hsl = HSLColor.fromColor(c);
  var out = c;
  for (var i = 0; i < 50 && _ratio(out, bg) < min; i++) {
    hsl = hsl.withLightness(
      (hsl.lightness + (darken ? -0.02 : 0.02)).clamp(0.0, 1.0),
    );
    out = hsl.toColor();
  }
  return out;
}

/// The B palette plus the accent, as a theme extension. Read with
/// `context.b`.
@immutable
class BColors extends ThemeExtension<BColors> {
  const BColors({
    required this.p,
    required this.dark,
    required this.accent,
    required this.accentText,
    required this.accentFill,
    required this.accentInk,
    required this.accentSoft,
  });

  final BPalette p;
  final bool dark;

  /// The raw accent (dots, underline, marker).
  final Color accent;

  /// The accent as text or an icon on bg/surf/surf2 (>= 4.5:1).
  final Color accentText;

  /// The accent as a solid fill under [accentInk] text (>= 4.5:1).
  final Color accentFill;
  final Color accentInk;

  /// Tinted fill for selected rows and chips.
  final Color accentSoft;

  Color get bg => p.bg;
  Color get surf => p.surf;
  Color get surf2 => p.surf2;
  Color get line => p.line;
  Color get fg => p.fg;
  Color get fg2 => p.fg2;
  Color get fg3 => p.fg3;
  Color get fg3Text => p.fg3Text;

  factory BColors.of(Brightness brightness, Color accent) {
    final dark = brightness == Brightness.dark;
    final p = dark ? BPalette.dark : BPalette.light;
    final text = ensureContrast(accent, p.surf2, darken: !dark);
    // Dark: dark ink on a lightened accent; light: white ink on a darkened one.
    final ink = dark ? AppAccent.ink : Colors.white;
    final fill = ensureContrast(accent, ink, darken: !dark);
    return BColors(
      p: p,
      dark: dark,
      accent: accent,
      accentText: text,
      accentFill: fill,
      accentInk: ink,
      accentSoft: accent.withValues(alpha: 0.14),
    );
  }

  @override
  BColors copyWith({Color? accent}) => accent == null
      ? this
      : BColors.of(dark ? Brightness.dark : Brightness.light, accent);

  @override
  BColors lerp(ThemeExtension<BColors>? other, double t) =>
      other is BColors && t >= 0.5 ? other : this;
}

/// Status colours (ok / warn / bad / idle) for the current brightness.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.ok,
    required this.warn,
    required this.bad,
    required this.idle,
  });

  final Color ok;
  final Color warn;
  final Color bad;
  final Color idle;

  @override
  StatusColors copyWith({Color? ok, Color? warn, Color? bad, Color? idle}) =>
      StatusColors(
        ok: ok ?? this.ok,
        warn: warn ?? this.warn,
        bad: bad ?? this.bad,
        idle: idle ?? this.idle,
      );

  @override
  StatusColors lerp(ThemeExtension<StatusColors>? other, double t) =>
      other is StatusColors && t >= 0.5 ? other : this;
}

/// Chart series colours.
@immutable
class ChartColors extends ThemeExtension<ChartColors> {
  const ChartColors({
    required this.series1,
    required this.series2,
    required this.track,
  });

  final Color series1;
  final Color series2;
  final Color track;

  @override
  ChartColors copyWith({Color? series1, Color? series2, Color? track}) =>
      ChartColors(
        series1: series1 ?? this.series1,
        series2: series2 ?? this.series2,
        track: track ?? this.track,
      );

  @override
  ChartColors lerp(ThemeExtension<ChartColors>? other, double t) =>
      other is ChartColors && t >= 0.5 ? other : this;
}

extension BContext on BuildContext {
  /// B colours; a plain `MaterialApp` (tests) falls back to the default theme.
  BColors get b {
    final theme = Theme.of(this);
    return theme.extension<BColors>() ??
        BColors.of(theme.brightness, AppAccent.color);
  }
}

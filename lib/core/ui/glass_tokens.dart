import 'package:flutter/material.dart';

import 'package:termiux/ui/tokens.dart';

/// Accent colour choices. [dynamic] uses Material You when the device has it.
enum AccentChoice {
  blue(Color(0xff2091f6)),
  crimson(Color(0xffdc143c)),
  cyan(Color(0xff22d3ee)),
  purple(Color(0xff9b6bff)),
  green(Color(0xff3ddc97)),
  dynamic(Color(0xff3ddc97));

  const AccentChoice(this.color);

  final Color color;

  static const defaultChoice = AccentChoice.green;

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

  // Flat B surfaces. The legacy glass widgets read these, so every screen
  // that still uses them gets the B look. There is no blur and no
  // translucency any more; the "Reduce transparency" preference stays so the
  // setting and its persisted value keep working, and it is always honoured
  // because nothing is translucent.
  BPalette get _p => dark ? BPalette.dark : BPalette.light;
  Color get bgTop => _p.bg;
  Color get cardBorder => _p.line;

  Color get shadow => Colors.transparent;

  Color get chromeFill => _p.bg;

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
          reduceTransparency: true,
        );
  }
}

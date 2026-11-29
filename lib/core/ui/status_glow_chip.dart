import 'package:flutter/material.dart';

/// Status chip with a coloured border and a soft glow (running, stopped,
/// warning, error). The glow is a static shadow, so it costs nothing per frame.
class StatusGlowChip extends StatelessWidget {
  const StatusGlowChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.glow = true,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = dark ? color : Color.lerp(color, Colors.black, 0.25)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.14 : 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withValues(alpha: dark ? 0.38 : 0.25),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: text),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Status colours used by chips, banners and charts.
class GlassStatusColors {
  const GlassStatusColors._();

  static const running = Color(0xff3ddc84);
  static const stopped = Color(0xff8a90a0);
  static const warning = Color(0xffffb020);
  static const error = Color(0xffff5470);
}

/// Thin rounded progress bar with a gradient fill, replacing the flat Material
/// linear indicator on usage lines.
class GlassProgressBar extends StatelessWidget {
  const GlassProgressBar({super.key, this.value, this.height = 6});

  /// 0..1, or null for an unfilled track.
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: dark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.08),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (value ?? 0).clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height),
                gradient: LinearGradient(
                  colors: [Color.lerp(accent, Colors.white, 0.25)!, accent],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

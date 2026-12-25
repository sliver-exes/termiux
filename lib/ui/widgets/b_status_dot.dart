import 'package:flutter/material.dart';

/// A 6 px status dot. Status is never colour only: pair it with a text label.
/// [glow] paints a static radial gradient (colour at 35% to transparent) in a
/// 14 px box behind the dot; it is never animated and uses no blur.
///
/// Give [label] (the status word) where the dot is the only signal; without it
/// the dot is decorative and hidden from screen readers.
class BStatusDot extends StatelessWidget {
  const BStatusDot(this.color, {super.key, this.glow = false, this.label});

  final Color color;
  final bool glow;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l = label;
    final core = _paint();
    return l == null
        ? ExcludeSemantics(child: core)
        : Semantics(label: l, excludeSemantics: true, child: core);
  }

  Widget _paint() {
    final dot = DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: const SizedBox.square(dimension: 6),
    );
    if (!glow) {
      return dot;
    }
    return SizedBox.square(
      dimension: 14,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
          ),
        ),
        child: Center(child: dot),
      ),
    );
  }
}

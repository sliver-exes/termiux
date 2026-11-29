import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';

/// Deep gradient with a few large, soft accent-colour blobs. The blobs are
/// radial gradients (soft by construction, no blur filter) inside a
/// [RepaintBoundary], so the layer is rasterised once and reused every frame.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _BackgroundPainter(
              top: glass.bgTop,
              bottom: glass.bgBottom,
              accent: glass.accent,
              dark: glass.dark,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        child,
      ],
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter({
    required this.top,
    required this.bottom,
    required this.accent,
    required this.dark,
  });

  final Color top;
  final Color bottom;
  final Color accent;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
    final strength = dark ? 0.30 : 0.20;
    _blob(
      canvas,
      size,
      const Offset(0.1, 0.05),
      size.shortestSide * 0.9,
      accent.withValues(alpha: strength),
    );
    _blob(
      canvas,
      size,
      const Offset(0.95, 0.42),
      size.shortestSide * 0.8,
      _shift(accent, 40).withValues(alpha: strength * 0.8),
    );
    _blob(
      canvas,
      size,
      const Offset(0.2, 1.0),
      size.shortestSide * 0.95,
      _shift(accent, -35).withValues(alpha: strength * 0.7),
    );
  }

  void _blob(Canvas canvas, Size size, Offset at, double radius, Color c) {
    final center = Offset(size.width * at.dx, size.height * at.dy);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [c, c.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  Color _shift(Color c, double degrees) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withHue((hsl.hue + degrees) % 360).toColor();
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) =>
      old.top != top ||
      old.bottom != bottom ||
      old.accent != accent ||
      old.dark != dark;
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';

/// Thin progress bar: a track and a fill that is transform-scaled, so a
/// progress update repaints without relayout. Give a fixed [value] or a
/// [listenable] that the bar alone listens to.
class BProgress extends StatelessWidget {
  const BProgress({
    super.key,
    this.value = 0,
    this.listenable,
    this.height = 3,
  });

  final double value;
  final ValueListenable<double>? listenable;
  final double height;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final l = listenable;
    return Semantics(
      value: '${((l?.value ?? value).clamp(0.0, 1.0) * 100).round()}%',
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          child: ColoredBox(
            color: b.p.track,
            child: l == null
                ? _Fill(value: value, color: b.accentFill)
                : ValueListenableBuilder<double>(
                    valueListenable: l,
                    builder: (_, v, _) => _Fill(value: v, color: b.accentFill),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Fill extends StatelessWidget {
  const _Fill({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.centerLeft,
    transform: Matrix4.diagonal3Values(value.clamp(0.0, 1.0), 1, 1),
    child: SizedBox.expand(child: ColoredBox(color: color)),
  );
}

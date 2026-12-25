import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Icon box of a list row: 1 px hairline, 8 dp radius, muted icon. A [color]
/// fills the box (host OS tiles carry their own colour).
class BIconTile extends StatelessWidget {
  const BIconTile({super.key, required this.icon, this.size = 40, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: color == null ? Border.all(color: b.line) : null,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Icon(
          icon,
          color: color == null ? b.fg2 : b.fg,
          size: size * 0.5,
        ),
      ),
    );
  }
}

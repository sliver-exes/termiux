import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';

/// Leading icon of a list row: 20 dp, muted. Menus use [BLeadingIcon.menuSize].
class BLeadingIcon extends StatelessWidget {
  const BLeadingIcon(this.icon, {super.key, this.size = listSize, this.color});

  static const listSize = 20.0;
  static const menuSize = 18.0;

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: size, color: color ?? context.b.fg2);
}

/// Label of a popup-menu entry: 18 dp icon, 12 dp gap, text.
class BMenuRow extends StatelessWidget {
  const BMenuRow(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      BLeadingIcon(icon, size: BLeadingIcon.menuSize),
      const SizedBox(width: 12),
      Flexible(child: Text(label)),
    ],
  );
}

import 'package:flutter/material.dart';

/// B button. Primary is an fg fill with bg ink, secondary an outlined 8 dp
/// box; both are painted 38 dp tall with a 48 dp hit area (from the theme).
class BButton extends StatelessWidget {
  const BButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final iconWidget = icon == null ? null : Icon(icon, size: 18);
    final child = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final Widget button = primary
        ? (iconWidget == null
              ? FilledButton(onPressed: onPressed, child: child)
              : FilledButton.icon(
                  onPressed: onPressed,
                  icon: iconWidget,
                  label: child,
                ))
        : (iconWidget == null
              ? OutlinedButton(onPressed: onPressed, child: child)
              : OutlinedButton.icon(
                  onPressed: onPressed,
                  icon: iconWidget,
                  label: child,
                ));
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

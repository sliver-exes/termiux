import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Light haptic tick for taps on actions.
void lightHaptic() {
  try {
    HapticFeedback.selectionClick();
  } on Object {
    // No haptics on this platform.
  }
}

/// "Fake glass": a translucent fill with a 1 px border, an inner highlight
/// and a soft shadow, drawn over the static background. It never blurs, so
/// long lists scroll smoothly at high refresh rates.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.color,
    this.onTap,
    this.onLongPress,
    this.radius = 20,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;

  /// Optional tint (for example a status colour), mixed over the glass fill.
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    if (onTap != null || onLongPress != null) {
      content = InkWell(
        borderRadius: borderRadius,
        onTap: onTap == null
            ? null
            : () {
                lightHaptic();
                onTap!();
              },
        onLongPress: onLongPress,
        child: content,
      );
    }
    // Termius preference rows are flat on the page background: no fill,
    // border or shadow.
    return Container(
      margin: margin,
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: clipBehavior,
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }
}

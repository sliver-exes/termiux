import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Section header: mono 11 w600 label over a hairline.
class BSectionHeader extends StatelessWidget {
  const BSectionHeader(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.s18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: b.line)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall!.copyWith(color: b.fg2),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A bordered surface: surf fill, 1 px line, 8 dp radius. No shadow, no clip
/// unless [clip] is set (clipping costs a layer).
class BPanel extends StatelessWidget {
  const BPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.tint,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// Status colour: draws the border in this colour at 45% (a banner).
  final Color? tint;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final radius = BorderRadius.circular(AppRadius.panel);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: tint == null ? b.surf : null,
        borderRadius: radius,
        border: Border.all(
          color: tint == null ? b.line : tint!.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: clip ? ClipRRect(borderRadius: radius, child: box) : box,
    );
  }
}

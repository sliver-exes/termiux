import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Small tag: 1 px border, radius 5, mono 11. [accent] colours it, [selected]
/// inverts it (fg fill, bg ink) like the filter chips of the mockup.
class BChip extends StatelessWidget {
  const BChip(
    this.label, {
    super.key,
    this.accent = false,
    this.selected = false,
    this.icon,
    this.onTap,
  });

  final String label;
  final bool accent;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final fg = selected ? b.bg : (accent ? b.accentText : b.fg);
    final border = selected
        ? b.fg
        : (accent ? b.accent.withValues(alpha: 0.45) : b.line);
    final chip = DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? b.fg : null,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFont.mono,
                fontSize: 11,
                height: 14 / 11,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.hit),
          child: Center(widthFactor: 1, child: chip),
        ),
      ),
    );
  }
}

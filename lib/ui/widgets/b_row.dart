import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// One list row: optional leading box (30 dp), title, subtitle, trailing,
/// hairline underneath. No card, no fill; a press flashes surf2. The painted
/// row is about 40 dp, the hit area never below 48 dp.
class BRow extends StatelessWidget {
  const BRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.mono = false,
    this.selected = false,
    this.selectable = false,
    this.divider = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpace.screen,
      vertical: AppSpace.rowV,
    ),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Title in mono (hostnames, paths, ids).
  final bool mono;
  final bool selected;

  /// Announce the selected state even while unselected (selection mode).
  final bool selectable;
  final bool divider;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    final titleStyle = text.titleMedium!.copyWith(
      color: b.fg,
      fontFamily: mono ? AppFont.mono : null,
      fontWeight: mono ? FontWeight.w500 : null,
      fontSize: mono ? 13.5 : null,
    );
    final sub = subtitle;
    return Material(
      color: selected ? b.accentSoft : Colors.transparent,
      child: MergeSemantics(
        child: Semantics(
          button: onTap != null,
          selected: selected || selectable ? selected : null,
          onLongPress: onLongPress,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            splashFactory: NoSplash.splashFactory,
            highlightColor: b.surf2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: divider ? Border(bottom: BorderSide(color: b.line)) : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSize.hit),
                child: Padding(
                  padding: padding,
                  child: Row(
                    children: [
                      if (leading != null) ...[
                        SizedBox(
                          width: AppSize.rowIcon,
                          height: AppSize.rowIcon,
                          child: Center(
                            child: IconTheme.merge(
                              data: IconThemeData(color: b.fg2, size: 20),
                              child: leading!,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: titleStyle,
                            ),
                            if (sub != null && sub.isNotEmpty)
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodyMedium!.copyWith(
                                  color: b.fg3Text,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: AppSpace.s8),
                        trailing!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

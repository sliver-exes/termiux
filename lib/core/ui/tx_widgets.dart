import 'package:flutter/material.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_surfaces.dart';

export 'package:termiux/core/ui/tx_forms.dart';
export 'package:termiux/core/ui/tx_surfaces.dart';

/// Icon box of a list row: 1 px hairline, 8 dp radius, muted icon. A [color]
/// fills the box (used for host OS tiles that carry their own colour).
class TxIconTile extends StatelessWidget {
  const TxIconTile({super.key, required this.icon, this.size = 40, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(Tx.radiusMedium),
        border: color == null ? Border.all(color: tx.border) : null,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Icon(
          icon,
          color: color == null ? tx.muted : tx.tileFg,
          size: size * 0.5,
        ),
      ),
    );
  }
}

/// A list row in the B style: leading box, title, subtitle, optional
/// trailing widget, hairline underneath. In selection mode the leading box
/// flips to a check mark and the row takes the accent tint.
class TxTile extends StatelessWidget {
  const TxTile({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.subtitleIcon,
    this.trailing,
    this.selected = false,
    this.selecting = false,
    this.onTap,
    this.onLongPress,
  });

  final Widget leading;
  final String title;
  final String? subtitle;

  /// Small (14 dp) icon in front of the subtitle metadata.
  final IconData? subtitleIcon;
  final Widget? trailing;
  final bool selected;

  /// True while any row of the list is selected (taps toggle selection).
  final bool selecting;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context).textTheme;
    final shown = selected
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: tx.accentStrong,
              borderRadius: BorderRadius.circular(Tx.radiusMedium),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(Icons.check_rounded, color: tx.onAccent, size: 20),
            ),
          )
        : leading;
    return Material(
      color: selected ? tx.accent.withValues(alpha: 0.14) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        splashFactory: NoSplash.splashFactory,
        highlightColor: tx.chip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: tx.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                shown,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.titleMedium?.copyWith(color: tx.text),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        Row(
                          children: [
                            if (subtitleIcon != null) ...[
                              TxLeading(subtitleIcon!, size: 14),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.bodyMedium?.copyWith(
                                  color: tx.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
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

/// Section header ("Groups", "Hosts", ...): mono label over a hairline.
class TxSectionHeader extends StatelessWidget {
  const TxSectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: tx.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tx.muted),
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty state: icon tile, bold title, one line of help and an inline primary
/// action (or any [child], for example an input field).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.child,
    this.lift = 30,
    this.bodyGap = 10,
  });

  /// Space between the title and the body text (dp).
  final double bodyGap;

  /// How far the block sits above the centre of the free area (dp). Negative
  /// values push it below the centre, as Termius does for its vault pages.
  final double lift;

  final IconData icon;
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          31,
          lift < 0 ? -2 * lift : 0,
          31,
          lift > 0 ? 2 * lift : 0,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Tx.radiusMedium),
                  border: Border.all(color: tx.border),
                ),
                child: Icon(icon, color: tx.muted, size: 26),
              ),
              const SizedBox(height: 30),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: tx.text,
                ),
              ),
              SizedBox(height: bodyGap),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.39,
                  color: tx.muted,
                ),
              ),
              if (child != null) ...[const SizedBox(height: 20), child!],
              if (actionLabel != null) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('emptyAction'),
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the "create" bottom sheet.
class SheetItem {
  const SheetItem(
    this.icon,
    this.label,
    this.onTap, {
    this.key,
    this.dividerBefore = false,
  });

  /// Draws a hairline and a larger gap above this row (Termius separates the
  /// create actions from the import action this way).
  final bool dividerBefore;

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Key? key;
}

/// Bottom sheet with a drag handle and icon rows (the FAB menu).
Future<void> showActionSheet(
  BuildContext context,
  List<SheetItem> items, {
  String? title,
}) {
  return showTxSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
            ),
          for (final item in items) ...[
            if (item.dividerBefore)
              SizedBox(
                height: 11.05,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20.2, 0.8, 20.2, 0),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: Theme.of(sheetContext).extension<TxColors>()!.border,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 9.1),
              child: InkWell(
                key: item.key,
                onTap: () {
                  Navigator.pop(sheetContext);
                  item.onTap();
                },
                child: SizedBox(
                  height: 38.1,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 20.2, right: 20.2),
                    child: Row(
                      children: [
                        Icon(
                          item.icon,
                          size: 18,
                          color: Theme.of(
                            sheetContext,
                          ).extension<TxColors>()!.muted,
                        ),
                        const SizedBox(width: 9.9),
                        Expanded(
                          child: Text(
                            item.label,
                            style: Theme.of(sheetContext).textTheme.labelLarge
                                ?.copyWith(fontWeight: FontWeight.w400),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// Pushes [page] on the root navigator (above the shell's bars).
Future<T?> pushPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// Hint colour of the Termius form rows (Group, Tags, SSH).
const txFormHint = Tx.formHintLight;

/// Leading icon of a list row: 20 dp, muted. Menus use [TxLeading.menuSize].
class TxLeading extends StatelessWidget {
  const TxLeading(this.icon, {super.key, this.size = listSize, this.color});

  static const listSize = 20.0;
  static const menuSize = 18.0;

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: size, color: color ?? context.tx.muted);
}

/// Label of a popup-menu entry: 18 dp icon, 12 dp gap, text.
class TxMenuRow extends StatelessWidget {
  const TxMenuRow(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      TxLeading(icon, size: TxLeading.menuSize),
      const SizedBox(width: 12),
      Flexible(child: Text(label)),
    ],
  );
}

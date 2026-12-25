import 'package:flutter/material.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_status.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';

/// The one surface every card, notice and pill is drawn on. [fill] picks a
/// token; nothing outside this file builds a `BoxDecoration` for a surface.
enum TxFill { card, variant, bg }

class TxCard extends StatelessWidget {
  const TxCard({
    super.key,
    required this.child,
    this.fill = TxFill.card,
    this.padding,
    this.margin,
    this.radius = Tx.radiusCard,
    this.height,
    this.width,
    this.tint,
    this.outlined = false,
    this.alignment,
    this.clip = Clip.none,
  });

  final Widget child;

  /// Clip the content to the rounded corners. Needed for rows that fill the
  /// card edge to edge; off by default so field labels at the corner survive.
  final Clip clip;
  final TxFill fill;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double? height;
  final double? width;

  /// Status colour (success/warn/danger): replaces the fill with its tint.
  final Color? tint;

  /// Kept for call sites; every B panel is bordered.
  final bool outlined;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final c = context.tx;
    final base = switch (fill) {
      TxFill.card => c.card,
      TxFill.variant => c.surfaceVariant,
      TxFill.bg => c.bg,
    };
    // B panel: flat fill and a 1 px hairline border. A status tint is a
    // transparent panel with a tinted border (the mockup's banner).
    return Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      alignment: alignment,
      decoration: BoxDecoration(
        color: tint == null ? base : null,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: tint == null ? c.border : tint!.withValues(alpha: 0.45),
        ),
      ),
      // Ink from ListTile/InkWell children paints on this, inside the card.
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: clip,
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    );
  }
}

/// A notice (info, warning, error) on a tinted [TxCard].
class TxBanner extends StatelessWidget {
  const TxBanner({
    super.key,
    required this.child,
    this.tone,
    this.outlined = false,
    this.padding = const EdgeInsets.all(Tx.s12),
  });

  final Widget child;

  /// Null draws a neutral [TxFill.variant] notice.
  final TxTone? tone;
  final bool outlined;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.tx;
    return TxCard(
      fill: TxFill.card,
      tint: tone?.of(c),
      outlined: outlined,
      radius: Tx.radiusCard,
      padding: padding,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: c.text),
        child: child,
      ),
    );
  }
}

/// Rows stacked in one [TxCard], separated by hairline dividers.
class TxListGroup extends StatelessWidget {
  const TxListGroup({super.key, required this.children, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) TxSectionHeader(title!),
        TxCard(
          clip: Clip.antiAlias,
          margin: const EdgeInsets.only(bottom: Tx.s12),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Shows a dialog. Every dialog in the app goes through here so the shape,
/// colours and button style come from one place (the theme's dialog theme).
Future<T?> showTxDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) => showBDialog<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
);

/// Shows a bottom sheet with the shared sheet style (drag handle, radius 12).
Future<T?> showTxSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useRootNavigator = true,
  bool useSafeArea = false,
  Color? backgroundColor,
  bool? showDragHandle,
  bool isDismissible = true,
  bool enableDrag = true,
}) => showModalBottomSheet<T>(
  context: context,
  builder: builder,
  isScrollControlled: isScrollControlled,
  useRootNavigator: useRootNavigator,
  showDragHandle: showDragHandle,
  useSafeArea: useSafeArea,
  backgroundColor: backgroundColor,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
);

/// Alert dialog with the shared title and button spacing.
class TxDialog extends StatelessWidget {
  const TxDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: title,
    content: content,
    actions: actions,
    scrollable: scrollable,
    actionsPadding: const EdgeInsets.fromLTRB(Tx.s16, 0, Tx.s16, Tx.s12),
  );
}

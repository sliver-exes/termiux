import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_status.dart';

/// Rounded icon tile used for list rows (hosts, groups, keys, ...).
class TxIconTile extends StatelessWidget {
  const TxIconTile({super.key, required this.icon, this.size = 40, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? tx.tile,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: tx.tileFg, size: size * 0.52),
    );
  }
}

/// A list row card: leading tile, title, subtitle, optional trailing widget.
/// In selection mode the leading tile flips to a check mark.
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
    final shown = selected
        ? Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tx.accentStrong,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.check_rounded, color: tx.onAccent, size: 20),
          )
        : leading;
    return Material(
      color: selected ? tx.fab.withValues(alpha: 0.55) : tx.card,
      borderRadius: BorderRadius.circular(Tx.radiusRow),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: KeyedSubtree(key: ValueKey(selected), child: shown),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 5.2),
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
                              style: Theme.of(
                                context,
                              ).textTheme.bodyMedium?.copyWith(color: tx.muted),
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
    );
  }
}

/// Section header ("Groups", "Hosts", ...).
class TxSectionHeader extends StatelessWidget {
  const TxSectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 20, 0, 11),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium
          ?.copyWith(
            fontWeight: FontWeight.w400,
            color: context.tx.text,
          ),
    ),
  );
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
        padding: EdgeInsets.fromLTRB(31, lift < 0 ? -2 * lift : 0, 31, lift > 0 ? 2 * lift : 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: tx.surfaceVariant,
                  borderRadius: BorderRadius.circular(Tx.radiusMedium),
                ),
                child: Icon(icon, color: tx.text, size: 28),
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
                          color: Theme.of(sheetContext).extension<TxColors>()!.muted,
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

/// White rounded card that groups form fields.
class TxFormCard extends StatelessWidget {
  const TxFormCard({
    super.key,
    this.title,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
    this.boldTitle = false,
  });

  final String? title;
  final List<Widget> children;
  final EdgeInsets padding;

  /// Draws the title as a dark 16 sp bold heading (Termius "Credentials").
  final bool boldTitle;

  @override
  Widget build(BuildContext context) {
    return TxCard(
      margin: const EdgeInsets.only(bottom: Tx.s12),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                title!,
                style: boldTitle
                    ? Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.tx.text,
                      )
                    : Theme.of(
                        context,
                      ).textTheme.titleSmall?.copyWith(color: context.tx.muted),
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}

/// A tappable form row that opens a chooser: label, current value, chevron.
class TxChooserRow extends StatelessWidget {
  const TxChooserRow({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: tx.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tx.muted),
                  ),
                  Text(
                    value == null || value!.isEmpty ? 'None' : value!,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: value == null || value!.isEmpty
                          ? tx.hint
                          : tx.text,
                    ),
                  ),
                ],
              ),
            ),
            if (value != null && value!.isNotEmpty && onClear != null)
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Clear',
                onPressed: onClear,
              )
            else
              Icon(Icons.chevron_right_rounded, color: tx.hint),
          ],
        ),
      ),
    );
  }
}


/// App bar back control: arrow plus the parent page title, as Termius draws
/// it (hit area 84.6 x 48 dp, arrow 24 dp, label 14 sp).
class TxBackLabel extends StatelessWidget {
  const TxBackLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4.2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: 'Back',
          child: InkWell(
            key: const Key('backLabel'),
            borderRadius: BorderRadius.circular(24),
            onTap: () => Navigator.maybePop(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 84.6, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.only(left: 12.2, right: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_back_rounded, size: 24),
                    const SizedBox(width: 4.9),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w400),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Hint colour of the Termius form rows (Group, Tags, SSH).
const txFormHint = Tx.formHintLight;

/// Underlined text field with a floating label, as the Termius host form
/// draws it: the label (12 sp) sits at the top of a 48.4 dp box once there is
/// a value or focus, the 16 sp value is centred [valueCenter] dp below the top
/// and the underline is at the bottom of the box.
class TxField extends StatefulWidget {
  const TxField({
    super.key,
    required this.controller,
    required this.label,
    this.keyboardType,
    this.validator,
    this.autocorrect = true,
    this.obscureText = false,
    this.suffix,
    this.height = 48.4,
    this.valueCenter = 29,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final bool autocorrect;
  final bool obscureText;
  final Widget? suffix;
  final double height;
  final double valueCenter;

  @override
  State<TxField> createState() => _TxFieldState();
}

class _TxFieldState extends State<TxField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context);
    final focused = _focus.hasFocus;
    final floated = focused || widget.controller.text.isNotEmpty;
    final valueStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w400,
      color: tx.text,
    );
    final lineHeight = (valueStyle?.fontSize ?? 15) * (valueStyle?.height ?? 1.2);
    return FormField<String>(
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: floated ? -2 : widget.valueCenter - 9,
                  child: IgnorePointer(
                    child: Text(
                      widget.label,
                      style: floated
                          ? theme.textTheme.bodySmall?.copyWith(
                              color: focused ? Tx.blue : tx.muted,
                            )
                          : valueStyle?.copyWith(color: txFormHint),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: widget.suffix == null ? 0 : 40,
                  top: widget.valueCenter - lineHeight / 2,
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    keyboardType: widget.keyboardType,
                    autocorrect: widget.autocorrect,
                    obscureText: widget.obscureText,
                    style: valueStyle,
                    onChanged: (_) => state.didChange(widget.controller.text),
                    decoration: const InputDecoration.collapsed(hintText: null),
                  ),
                ),
                if (widget.suffix != null)
                  Positioned(
                    right: 0,
                    top: widget.valueCenter - 20,
                    child: widget.suffix!,
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: focused ? 2 : 1,
                    color: focused ? Tx.blue : Tx.lightGrey4,
                  ),
                ),
              ],
            ),
          ),
          if (state.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                state.errorText!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A form row that opens a chooser, drawn inline: hint ("Group") at the left,
/// the chosen value after it and a round clear button when something is set.
class TxInlineChooser extends StatelessWidget {
  const TxInlineChooser({
    super.key,
    required this.label,
    this.value,
    this.onTap,
    this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context);
    final has = value != null && value!.isNotEmpty;
    return SizedBox(
      height: 62.1,
      child: Stack(
        children: [
          Positioned.fill(child: InkWell(onTap: onTap)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 8.7,
            child: Container(height: 1, color: Tx.lightGrey4),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: false,
              child: Row(
                children: [
                  SizedBox(
                    width: 61.3,
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w400,
                        color: txFormHint,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      has ? value! : '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w400,
                        color: tx.text,
                      ),
                    ),
                  ),
                  if (has && onClear != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 2.6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: onClear,
                        child: Tooltip(
                          message: 'Clear',
                          child: Container(
                            width: 35,
                            height: 35,
                            decoration: const BoxDecoration(
                              color: Tx.blue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Tx.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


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

  /// Draws a 1 dp token border (or a 2 dp border in [tint] when tinted).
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
    return Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      alignment: alignment,
      decoration: BoxDecoration(
        color: tint == null ? base : Color.alphaBlend(c.toneFill(tint!), c.card),
        borderRadius: BorderRadius.circular(radius),
        border: outlined
            ? Border.all(
                color: tint ?? c.border,
                width: tint == null ? 1 : 2,
              )
            : null,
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

/// Segment label that shrinks instead of wrapping at large text scales.
class TxSegmentLabel extends StatelessWidget {
  const TxSegmentLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false),
  );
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
      fill: TxFill.variant,
      tint: tone?.of(c),
      outlined: outlined,
      radius: Tx.s12,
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
}) => showDialog<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
);

/// Shows a bottom sheet with the shared sheet style (drag handle, radius 28).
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

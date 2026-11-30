import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';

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
    this.trailing,
    this.selected = false,
    this.selecting = false,
    this.onTap,
    this.onLongPress,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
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
              color: tx.accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.check_rounded, color: Colors.white),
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10.1),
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
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: tx.muted),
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
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0xff212121)
                : null,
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
                  color: const Color(0xffe3e8ea),
                  borderRadius: BorderRadius.circular(10),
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
  return showModalBottomSheet<void>(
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
              const SizedBox(
                height: 11.05,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20.2, 0.8, 20.2, 0),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: Tx.lightGrey5,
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
                          size: 16,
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: padding,
      decoration: BoxDecoration(
        color: context.tx.card,
        borderRadius: BorderRadius.circular(Tx.radiusCard),
      ),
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
            child: SizedBox(
              width: 84.6,
              height: 48,
              child: Padding(
                padding: const EdgeInsets.only(left: 12.2),
                child: Row(
                  children: [
                    const Icon(Icons.arrow_back_rounded, size: 24),
                    const SizedBox(width: 4.9),
                    Expanded(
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
const txFormHint = Color(0xff8fa1a8);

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
                              color: Colors.white,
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

import 'package:flutter/material.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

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
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w400,
                        ),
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
    final lineHeight =
        (valueStyle?.fontSize ?? 15) * (valueStyle?.height ?? 1.2);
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
                              color: focused ? tx.accentText : tx.muted,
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
                    color: focused ? tx.accent : tx.border,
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
            child: Container(height: 1, color: tx.border),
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
                            decoration: BoxDecoration(
                              color: tx.accentStrong,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: tx.onAccent,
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

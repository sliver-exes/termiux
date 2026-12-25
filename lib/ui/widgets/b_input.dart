import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/ui/tokens.dart';

/// Text input: outlined, 8 dp radius, 40 dp painted. Look comes from the
/// theme's inputDecorationTheme.
class BInput extends StatelessWidget {
  const BInput({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.labelText,
    this.prefixIcon,
    this.suffix,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.mono = false,
    this.inputFormatters,
    this.maxLines = 1,
    this.enabled,
    this.autocorrect,
    this.enableSuggestions,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? labelText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool mono;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLines;
  final bool? enabled;

  /// Defaults to off for [mono] and [obscureText] fields (hosts, paths, ids,
  /// secrets), on for plain text.
  final bool? autocorrect;
  final bool? enableSuggestions;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppSize.input),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      enabled: enabled,
      autocorrect: autocorrect ?? !(mono || obscureText),
      enableSuggestions: enableSuggestions ?? !(mono || obscureText),
      textCapitalization: textCapitalization,
      style: mono
          ? const TextStyle(fontFamily: AppFont.mono, fontSize: 13.5)
          : null,
      decoration: InputDecoration(
        hintText: hintText,
        labelText: labelText,
        suffixIcon: suffix,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18),
      ),
    ),
  );
}

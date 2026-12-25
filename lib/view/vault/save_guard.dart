import 'dart:io';

import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';

/// Shared Save handling for the vault editors: one save at a time, and a
/// failed write is shown instead of escaping as an unhandled error.
mixin SaveGuard<T extends StatefulWidget> on State<T> {
  bool saving = false;

  /// Runs [save] unless one is already running. The editor stays open when it
  /// throws.
  Future<void> guardedSave(Future<void> Function() save) async {
    if (saving) {
      return;
    }
    setState(() => saving = true);
    try {
      await save();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(saveErrorMessage(e))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }
}

/// A sentence for a failed save.
String saveErrorMessage(Object e) {
  if (e is FileSystemException) {
    final text = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    if (e.osError?.errorCode == 28 || text.contains('no space')) {
      return 'Could not save: not enough free space.';
    }
  }
  return 'Could not save: storage error.';
}

/// A titled group of editor fields: mono section header over a bordered
/// panel, fields 12 dp apart.
class EditorSection extends StatelessWidget {
  const EditorSection({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final spaced = <Widget>[
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(height: AppSpace.s12),
        children[i],
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          BSectionHeader(title!),
          const SizedBox(height: AppSpace.s8),
        ],
        BPanel(
          margin: const EdgeInsets.only(bottom: AppSpace.s12),
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: spaced,
          ),
        ),
      ],
    );
  }
}

/// A validated text field in the B input style (look from the theme).
class EditorField extends StatelessWidget {
  const EditorField({
    super.key,
    required this.controller,
    required this.label,
    this.keyboardType,
    this.validator,
    this.autocorrect = true,
    this.obscureText = false,
    this.suffix,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final bool autocorrect;
  final bool obscureText;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    autocorrect: autocorrect,
    enableSuggestions: autocorrect,
    obscureText: obscureText,
    validator: validator,
    decoration: InputDecoration(labelText: label, suffixIcon: suffix),
  );
}

/// A row that opens a chooser: label, current value (or "None"), and a clear
/// button once something is set.
class ChooserField extends StatelessWidget {
  const ChooserField({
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
    final b = context.b;
    final has = value != null && value!.isNotEmpty;
    return BRow(
      title: label,
      subtitle: has ? value : 'None',
      leading: Icon(icon, size: 20, color: b.fg2),
      trailing: has && onClear != null
          ? IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Clear',
              onPressed: onClear,
            )
          : Icon(Icons.chevron_right_rounded, color: b.fg3),
      onTap: onTap,
      divider: false,
      padding: EdgeInsets.zero,
    );
  }
}

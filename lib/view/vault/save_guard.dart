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
  bool _edited = false;

  /// Runs [change] in setState and marks the editor as having unsaved edits.
  void edited(VoidCallback change) => setState(() {
    _edited = true;
    change();
  });

  /// Marks unsaved edits (a text field changed).
  void markEdited() {
    if (!_edited) {
      setState(() => _edited = true);
    }
  }

  /// Back leaves at once when nothing changed. With unsaved edits it asks
  /// first, and it never leaves while a save is running.
  Widget guardPop(Widget child) => PopScope(
    canPop: !saving && !_edited,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || saving) {
        return;
      }
      final nav = Navigator.of(context);
      if (await confirmDiscard(context) && mounted) {
        nav.pop();
      }
    },
    child: child,
  );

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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(e))));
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

/// A single-choice selector: a [SegmentedButton] at normal text sizes, a
/// wrapping row of choice chips once the text scale would make the segments
/// overflow.
class ChoiceSegments<T> extends StatelessWidget {
  const ChoiceSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    if (!large) {
      return SegmentedButton<T>(
        segments: [
          for (final e in options.entries)
            ButtonSegment<T>(value: e.key, label: Text(e.value)),
        ],
        selected: {selected},
        onSelectionChanged: (s) => onChanged(s.first),
      );
    }
    return Wrap(
      spacing: AppSpace.s8,
      runSpacing: AppSpace.s8,
      children: [
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == selected,
            onSelected: (_) => onChanged(e.key),
          ),
      ],
    );
  }
}

/// Asks whether to drop unsaved edits. True when the user chose Discard.
Future<bool> confirmDiscard(BuildContext context) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('editorDiscard'),
      title: const Text('Discard changes?'),
      content: const Text('You have unsaved changes.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep editing'),
        ),
        TextButton(
          key: const Key('editorDiscardYes'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard == true;
}

/// Back handling for the key generate/import pages: no leaving while [busy]
/// (the work would finish unseen), and a question before dropping typed data.
class LeaveGuard extends StatelessWidget {
  const LeaveGuard({
    super.key,
    required this.busy,
    required this.dirty,
    required this.child,
  });

  final bool busy;
  final bool dirty;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && !dirty,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) {
        return;
      }
      final nav = Navigator.of(context);
      if (await confirmDiscard(context)) {
        nav.pop();
      }
    },
    child: child,
  );
}

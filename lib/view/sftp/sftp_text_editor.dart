import 'dart:async';
import 'package:flutter/material.dart';
import 'package:termiux/ui/tokens.dart';

class SftpTextEditor extends StatefulWidget {
  const SftpTextEditor({
    super.key,
    required this.name,
    required this.initial,
    required this.onSave,
  });
  final String name;
  final String initial;
  final Future<void> Function(String) onSave;

  @override
  State<SftpTextEditor> createState() => SftpTextEditorState();
}

class SftpTextEditorState extends State<SftpTextEditor> {
  late final _text = TextEditingController(text: widget.initial);
  bool _saving = false;

  /// Flips only when the text starts or stops differing from the original,
  /// so typing does not rebuild the screen.
  late final ValueNotifier<bool> _dirtyNotifier = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _text.addListener(_syncDirty);
  }

  void _syncDirty() {
    final d = _dirty;
    if (d != _dirtyNotifier.value) _dirtyNotifier.value = d;
  }

  @override
  void dispose() {
    _text
      ..removeListener(_syncDirty)
      ..dispose();
    _dirtyNotifier.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(_text.text);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  bool get _dirty => _text.text != widget.initial;

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('editorDiscard'),
        title: const Text('Discard changes?'),
        content: Text('${widget.name} has unsaved changes.'),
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
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _dirtyNotifier,
    builder: (context, dirty, child) => PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmDiscard());
      },
      child: child!,
    ),
    child: _scaffold(context),
  );

  Widget _scaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.name),
      actions: [
        TextButton(
          key: const Key('editorSave'),
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s12),
        child: TextField(
          controller: _text,
          expands: true,
          maxLines: null,
          minLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(
            fontFamily: AppFont.mono,
            fontSize: 12,
            height: 18 / 12,
          ),
          decoration: const InputDecoration(border: InputBorder.none),
        ),
      ),
    ),
  );
}

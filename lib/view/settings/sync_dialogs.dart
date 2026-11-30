import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/sync/passphrase_strength.dart';
import 'package:termiux/sync/rclone_remote.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

class NewPassphrase {
  const NewPassphrase({this.current, required this.next});
  final String? current;
  final String next;
}

/// Passphrase entered twice with a strength hint. With [askCurrent] a field
/// for the current passphrase comes first (change passphrase).
Future<NewPassphrase?> showNewPassphraseDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  bool askCurrent = false,
}) {
  return showGlassDialog<NewPassphrase>(
    context: context,
    builder: (context) => _NewPassphraseDialog(
      title: title,
      confirmLabel: confirmLabel,
      askCurrent: askCurrent,
    ),
  );
}

class _NewPassphraseDialog extends StatefulWidget {
  const _NewPassphraseDialog({
    required this.title,
    required this.confirmLabel,
    required this.askCurrent,
  });
  final String title;
  final String confirmLabel;
  final bool askCurrent;

  @override
  State<_NewPassphraseDialog> createState() => _NewPassphraseDialogState();
}

class _NewPassphraseDialogState extends State<_NewPassphraseDialog> {
  final _current = TextEditingController();
  final _first = TextEditingController();
  final _second = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strength = passphraseStrength(_first.text);
    final match = _first.text == _second.text;
    final ok =
        strength != PassphraseStrength.tooShort &&
        match &&
        (!widget.askCurrent || _current.text.isNotEmpty);
    return TxDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.askCurrent)
              TextField(
                key: const Key('currentPassphrase'),
                controller: _current,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current passphrase',
                ),
                onChanged: (_) => setState(() {}),
              ),
            TextField(
              key: const Key('newPassphrase'),
              controller: _first,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Passphrase',
                helperText: _first.text.isEmpty
                    ? 'Lose it and synced data cannot be recovered'
                    : passphraseHint(strength),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_first.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(
                  value:
                      (strength.index) / (PassphraseStrength.values.length - 1),
                ),
              ),
            TextField(
              key: const Key('confirmPassphrase'),
              controller: _second,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Repeat passphrase',
                errorText: _second.text.isNotEmpty && !match
                    ? 'Does not match'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('passphraseConfirm'),
          onPressed: ok
              ? () => Navigator.of(context).pop(
                  NewPassphrase(
                    current: widget.askCurrent ? _current.text : null,
                    next: _first.text,
                  ),
                )
              : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// One passphrase (join a vault, import a backup from another vault).
Future<String?> showPassphraseDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
}) => showGlassDialog<String>(
  context: context,
  builder: (context) => _TextPromptDialog(
    title: title,
    confirmLabel: confirmLabel,
    label: 'Passphrase',
    fieldKey: const Key('passphraseField'),
    obscure: true,
  ),
);

/// Dialog owning its text controller, so it is disposed with the dialog and
/// not while the exit animation still draws the field.
class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.confirmLabel,
    required this.label,
    this.fieldKey,
    this.obscure = false,
  });
  final String title;
  final String confirmLabel;
  final String label;
  final Key? fieldKey;
  final bool obscure;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // A passphrase is taken exactly as typed; other values are trimmed.
  String _value(String v) => widget.obscure ? v : v.trim();

  @override
  Widget build(BuildContext context) => TxDialog(
    title: Text(widget.title),
    content: TextField(
      key: widget.fieldKey,
      controller: _controller,
      obscureText: widget.obscure,
      autofocus: true,
      decoration: InputDecoration(labelText: widget.label),
      onSubmitted: (v) => Navigator.of(context).pop(_value(v)),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_value(_controller.text)),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showGlassDialog<bool>(
    context: context,
    builder: (context) => TxDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> showChoiceDialog(
  BuildContext context, {
  required String title,
  required List<String> choices,
}) => showGlassDialog<String>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: [
      for (final c in choices)
        ListTile(title: Text(c), onTap: () => Navigator.of(context).pop(c)),
    ],
  ),
);

/// Browses folders of [remote] with `lsjson --dirs-only`. Returns the chosen
/// folder path inside the remote ('' for its root), or null if cancelled.
Future<String?> showFolderBrowser(
  BuildContext context, {
  required RcloneRemote rclone,
  required String remote,
  String start = '',
}) => showGlassDialog<String>(
  context: context,
  builder: (context) =>
      _FolderBrowser(rclone: rclone, remote: remote, start: start),
);

class _FolderBrowser extends StatefulWidget {
  const _FolderBrowser({
    required this.rclone,
    required this.remote,
    required this.start,
  });
  final RcloneRemote rclone;
  final String remote;
  final String start;

  @override
  State<_FolderBrowser> createState() => _FolderBrowserState();
}

class _FolderBrowserState extends State<_FolderBrowser> {
  late List<String> _parts = widget.start.isEmpty
      ? []
      : widget.start.split('/');
  List<String>? _dirs;
  String? _error;

  String get _path => _parts.join('/');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _dirs = null;
      _error = null;
    });
    try {
      final entries = await widget.rclone.lsjson(
        '${widget.remote}:$_path',
        dirsOnly: true,
      );
      if (!mounted) return;
      setState(
        () =>
            _dirs = [for (final e in entries ?? const <RemoteEntry>[]) e.name]
              ..sort(),
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _newFolder() async {
    final name = await showGlassDialog<String>(
      context: context,
      builder: (context) => const _TextPromptDialog(
        title: 'New folder',
        confirmLabel: 'Create',
        label: 'Name',
      ),
    );
    if (name != null && name.isNotEmpty && !name.contains('/')) {
      // The folder appears on first upload; just step into it.
      _parts = [..._parts, name];
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return TxDialog(
      title: Text('${widget.remote}:/$_path'),
      content: SizedBox(
        width: 360,
        height: 320,
        child: _error != null
            ? Text(_error!)
            : _dirs == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  if (_parts.isNotEmpty)
                    ListTile(
                      leading: const TxLeading(Icons.arrow_upward_rounded),
                      title: const Text('..'),
                      onTap: () {
                        _parts = _parts.sublist(0, _parts.length - 1);
                        _load();
                      },
                    ),
                  for (final d in _dirs!)
                    ListTile(
                      leading: const TxLeading(Icons.folder_rounded),
                      title: Text(d),
                      onTap: () {
                        _parts = [..._parts, d];
                        _load();
                      },
                    ),
                  if (_dirs!.isEmpty)
                    const ListTile(
                      leading: TxLeading(Icons.folder_open_rounded),
                      title: Text('No sub-folders'),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: _newFolder, child: const Text('New folder')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('useFolder'),
          onPressed: () => Navigator.of(context).pop(_path),
          child: const Text('Use this folder'),
        ),
      ],
    );
  }
}

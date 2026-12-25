import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/key_tools.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_action_sheet.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/identity_editor.dart';
import 'package:termiux/view/vault/key_detail.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Keychain: SSH keys and identities.
class KeychainPage extends StatelessWidget {
  const KeychainPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    return EntryListPage(
      title: 'Keychain',
      showBack: showBack,
      deleteNoun: 'item',
      deleteMany: s.store.deleteAll,
      searchHint: 'Search keychain',
      entries: () => [
        for (final k in s.keys.list())
          ListEntry(
            id: k.id,
            title: k.label,
            subtitle: 'Key type: ${(k.algorithm ?? 'unknown').toUpperCase()}',
            subtitleIcon: Icons.vpn_key_rounded,
            section: 'SSH keys',
            leading: const BIconTile(icon: Icons.key_rounded),
            updatedAt: s.store.get(k.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, KeyDetail(sshKey: k)),
            onEdit: (ctx) => pushPage<void>(ctx, KeyDetail(sshKey: k)),
            delete: () => s.keys.delete(k.id),
            restore: () => s.store.restore(k.id),
          ),
        for (final i in s.identities.list())
          ListEntry(
            id: i.id,
            title: i.label,
            subtitle: i.username,
            subtitleIcon: Icons.person_rounded,
            section: 'Identities',
            leading: const BIconTile(icon: Icons.person_rounded),
            updatedAt: s.store.get(i.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, IdentityEditor(identity: i)),
            onEdit: (ctx) => pushPage<void>(ctx, IdentityEditor(identity: i)),
            delete: () => s.identities.delete(i.id),
            restore: () => s.store.restore(i.id),
          ),
      ],
      changes: [s.keys.watch(), s.identities.watch()],
      fabItems: (ctx) => [
        BSheetItem(
          Icons.person_add_alt_rounded,
          'New identity',
          () => pushPage<void>(ctx, const IdentityEditor()),
          key: const Key('newIdentity'),
        ),
        BSheetItem(
          Icons.key_rounded,
          'New SSH key',
          () => showNewKeySheet(ctx),
          key: const Key('newSshKey'),
        ),
      ],
      empty: (ctx) => BEmptyState(
        icon: Icons.key_rounded,
        title: 'Add a key or identity',
        text: 'Keys and identities can be attached to hosts and reused.',
        actionLabel: 'New SSH key',
        onAction: () => showNewKeySheet(ctx),
      ),
    );
  }
}

/// "New SSH key": Generate, Paste, or Import from a file.
Future<void> showNewKeySheet(BuildContext context) =>
    showBActionSheet(context, [
      BSheetItem(
        Icons.auto_awesome_rounded,
        'Generate',
        () => pushPage<void>(context, const KeyGenerateEditor()),
        key: const Key('keyGenerate'),
      ),
      BSheetItem(
        Icons.content_paste_rounded,
        'Paste',
        () => pushPage<void>(context, const KeyImportEditor()),
        key: const Key('keyPaste'),
      ),
      BSheetItem(Icons.upload_file_rounded, 'Import from file', () async {
        String? text;
        try {
          final f = await FilePicker.pickFile(
            dialogTitle: 'Choose a private key',
          );
          if (f?.path != null) {
            text = await File(f!.path!).readAsString();
          }
        } on Object catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not read the file: $e')),
            );
          }
          return;
        }
        if (text != null && context.mounted) {
          await pushPage<void>(context, KeyImportEditor(initialText: text));
        }
      }, key: const Key('keyFile')),
    ], title: 'New SSH key');

Future<SshKey> _saveKeyInfo(
  KeyInfo info, {
  required String label,
  String? passphrase,
}) => Services.instance.keys.save(
  SshKey(
    label: label,
    privateKeyPem: info.privateOpenssh,
    publicKey: info.publicOpenssh,
    passphrase: passphrase,
    algorithm: info.keyType,
  ),
);

/// Generate a key pair (ED25519 or RSA 4096) with the Rust key tools.
class KeyGenerateEditor extends StatefulWidget {
  const KeyGenerateEditor({super.key});

  @override
  State<KeyGenerateEditor> createState() => _KeyGenerateEditorState();
}

class _KeyGenerateEditorState extends State<KeyGenerateEditor> {
  final _name = TextEditingController();
  final _pass = TextEditingController();
  var _kind = GeneratedKeyKind.ed25519;
  var _savePass = true;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the key a name');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pass = _pass.text.isEmpty ? null : _pass.text;
      final info = await KeyTools.generate(
        _kind,
        comment: name,
        passphrase: pass,
      );
      if (!mounted) {
        return;
      }
      final saved = await _saveKeyInfo(
        info,
        label: name,
        passphrase: _savePass ? pass : null,
      );
      if (!mounted) {
        return;
      }
      unawaited(
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => KeyDetail(sshKey: saved)),
        ),
      );
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is SshException ? e.message : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_name, _pass]),
    builder: (context, _) => LeaveGuard(
      busy: _busy,
      dirty: _name.text.isNotEmpty || _pass.text.isNotEmpty,
      child: _editor(context),
    ),
  );

  Widget _editor(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: const Text('Generate key'),
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EditorSection(
              children: [
                TextField(
                  key: const Key('keyName'),
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                DropdownButtonFormField<GeneratedKeyKind>(
                  key: const Key('keyType'),
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                      value: GeneratedKeyKind.ed25519,
                      child: Text(
                        'ED25519 (OpenSSH 6.5+)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: GeneratedKeyKind.rsa4096,
                      child: Text(
                        'RSA 4096 (legacy devices)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _kind = v ?? _kind),
                ),
                TextField(
                  key: const Key('keyPassphrase'),
                  controller: _pass,
                  enabled: !_busy,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Passphrase (optional)',
                  ),
                ),
                if (_pass.text.isNotEmpty)
                  Material(
                    type: MaterialType.transparency,
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _savePass,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _savePass = v ?? true),
                      title: const Text('Save passphrase'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            BButton(
              key: const Key('keyGenerateGo'),
              onPressed: _busy ? null : _generate,
              label: _busy ? 'Generating...' : 'Generate',
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Paste (or load from a file) an existing private key and save it.
class KeyImportEditor extends StatefulWidget {
  const KeyImportEditor({super.key, this.initialText});

  final String? initialText;

  @override
  State<KeyImportEditor> createState() => _KeyImportEditorState();
}

class _KeyImportEditorState extends State<KeyImportEditor> {
  final _name = TextEditingController();
  late final _text = TextEditingController(text: widget.initialText);
  final _pass = TextEditingController();
  var _needPass = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _text, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _import() async {
    final name = _name.text.trim();
    if (name.isEmpty || _text.text.trim().isEmpty) {
      setState(() => _error = 'Name and key text are required');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pass = _pass.text.isEmpty ? null : _pass.text;
      final info = await KeyTools.import(_text.text, passphrase: pass);
      if (!mounted) {
        return;
      }
      final saved = await _saveKeyInfo(info, label: name, passphrase: pass);
      if (!mounted) {
        return;
      }
      unawaited(
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => KeyDetail(sshKey: saved)),
        ),
      );
    } on SshKeyPassphraseException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _needPass = true;
        _error = e.wrong ? 'Wrong passphrase' : 'This key needs a passphrase';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is SshException ? e.message : '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_name, _text, _pass]),
    child: _editor(context),
    builder: (context, child) => LeaveGuard(
      busy: _busy,
      dirty:
          _name.text.isNotEmpty ||
          _pass.text.isNotEmpty ||
          _text.text != (widget.initialText ?? ''),
      child: child!,
    ),
  );

  Widget _editor(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: const Text('Add SSH key'),
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EditorSection(
              children: [
                TextField(
                  key: const Key('importName'),
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  key: const Key('importText'),
                  controller: _text,
                  enabled: !_busy,
                  minLines: 5,
                  maxLines: 10,
                  style: const TextStyle(
                    fontFamily: AppFont.mono,
                    fontSize: 12,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Private key',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_needPass)
                  TextField(
                    key: const Key('importPassphrase'),
                    controller: _pass,
                    enabled: !_busy,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Passphrase'),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            BButton(
              key: const Key('importGo'),
              onPressed: _busy ? null : _import,
              label: _busy ? 'Importing...' : 'Import',
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}

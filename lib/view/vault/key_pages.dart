import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/key_tools.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/vault/choosers.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/page_frame.dart';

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
      searchHint: 'Search keychain',
      entries: () => [
        for (final k in s.keys.list())
          ListEntry(
            id: k.id,
            title: k.label,
            subtitle: 'Key type: ${(k.algorithm ?? 'unknown').toUpperCase()}',
            subtitleIcon: Icons.vpn_key_rounded,
            section: 'SSH keys',
            leading: const TxIconTile(icon: Icons.key_rounded),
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
            leading: const TxIconTile(icon: Icons.person_rounded),
            updatedAt: s.store.get(i.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, IdentityEditor(identity: i)),
            onEdit: (ctx) => pushPage<void>(ctx, IdentityEditor(identity: i)),
            delete: () => s.identities.delete(i.id),
            restore: () => s.store.restore(i.id),
          ),
      ],
      changes: [s.keys.watch(), s.identities.watch()],
      fabItems: (ctx) => [
        SheetItem(
          Icons.person_add_alt_rounded,
          'New identity',
          () => pushPage<void>(ctx, const IdentityEditor()),
          key: const Key('newIdentity'),
        ),
        SheetItem(
          Icons.key_rounded,
          'New SSH key',
          () => showNewKeySheet(ctx),
          key: const Key('newSshKey'),
        ),
      ],
      empty: (ctx) => EmptyState(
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
Future<void> showNewKeySheet(BuildContext context) => showActionSheet(context, [
  SheetItem(
    Icons.auto_awesome_rounded,
    'Generate',
    () => pushPage<void>(context, const KeyGenerateEditor()),
    key: const Key('keyGenerate'),
  ),
  SheetItem(
    Icons.content_paste_rounded,
    'Paste',
    () => pushPage<void>(context, const KeyImportEditor()),
    key: const Key('keyPaste'),
  ),
  SheetItem(Icons.upload_file_rounded, 'Import from file', () async {
    String? text;
    try {
      final f = await FilePicker.pickFile(dialogTitle: 'Choose a private key');
      if (f?.path != null) {
        text = await File(f!.path!).readAsString();
      }
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not read the file: $e')));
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
      final saved = await _saveKeyInfo(
        info,
        label: name,
        passphrase: _savePass ? pass : null,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => KeyDetail(sshKey: saved)),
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,title: const Text('Generate key')),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TxFormCard(
              children: [
                TextField(
                  key: const Key('keyName'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<GeneratedKeyKind>(
                  key: const Key('keyType'),
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                      value: GeneratedKeyKind.ed25519,
                      child: Text('ED25519 (OpenSSH 6.5+)'),
                    ),
                    DropdownMenuItem(
                      value: GeneratedKeyKind.rsa4096,
                      child: Text('RSA 4096 (legacy devices)'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _kind = v ?? _kind),
                ),
                TextField(
                  key: const Key('keyPassphrase'),
                  controller: _pass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Passphrase (optional)',
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _savePass,
                  onChanged: (v) => setState(() => _savePass = v ?? true),
                  title: const Text('Save passphrase'),
                  controlAffinity: ListTileControlAffinity.leading,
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
            FilledButton(
              key: const Key('keyGenerateGo'),
              onPressed: _busy ? null : _generate,
              child: Text(_busy ? 'Generating...' : 'Generate'),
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
      final saved = await _saveKeyInfo(info, label: name, passphrase: pass);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => KeyDetail(sshKey: saved)),
      );
    } on SshKeyPassphraseException catch (e) {
      setState(() {
        _busy = false;
        _needPass = true;
        _error = e.wrong ? 'Wrong passphrase' : 'This key needs a passphrase';
      });
    } on Object catch (e) {
      setState(() {
        _busy = false;
        _error = e is SshException ? e.message : '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,title: const Text('Add SSH key')),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TxFormCard(
              children: [
                TextField(
                  key: const Key('importName'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  key: const Key('importText'),
                  controller: _text,
                  minLines: 5,
                  maxLines: 10,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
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
            FilledButton(
              key: const Key('importGo'),
              onPressed: _busy ? null : _import,
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Key detail: name, fingerprint, public key (copyable).
class KeyDetail extends StatefulWidget {
  const KeyDetail({super.key, required this.sshKey});

  final SshKey sshKey;

  @override
  State<KeyDetail> createState() => _KeyDetailState();
}

class _KeyDetailState extends State<KeyDetail> {
  late final _name = TextEditingController(text: widget.sshKey.label);
  String? _fingerprint;

  @override
  void initState() {
    super.initState();
    _loadFingerprint();
  }

  Future<void> _loadFingerprint() async {
    final pub = widget.sshKey.publicKey;
    if (pub == null) {
      return;
    }
    try {
      final f = await KeyTools.fingerprintOfPublic(pub);
      if (mounted) {
        setState(() => _fingerprint = f);
      }
    } on Object {
      // The Rust core may be missing (tests); the fingerprint is optional.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final k = widget.sshKey;
    await Services.instance.keys.save(
      SshKey(
        id: k.id,
        label: _name.text.trim().isEmpty ? k.label : _name.text.trim(),
        privateKeyPem: k.privateKeyPem,
        publicKey: k.publicKey,
        passphrase: k.passphrase,
        algorithm: k.algorithm,
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.sshKey;
    final tx = context.tx;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: const Text('SSH key'),
        actions: [
          IconButton(
            key: const Key('saveKey'),
            tooltip: 'Save',
            icon: const Icon(Icons.check_rounded),
            onPressed: _save,
          ),
        ],
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TxFormCard(
              children: [
                Row(
                  children: [
                    const TxIconTile(icon: Icons.key_rounded, size: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Type: ${(k.algorithm ?? 'unknown').toUpperCase()}',
                          ),
                          Text(
                            _fingerprint ?? '',
                            style: TextStyle(color: tx.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                TextField(
                  key: const Key('keyDetailName'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                if (k.publicKey != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Public key',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tx.muted),
                  ),
                  SelectableText(
                    k.publicKey!,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: k.publicKey!),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Public key copied')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy public key'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Identity: a named login (username plus password and/or key).
class IdentityEditor extends StatefulWidget {
  const IdentityEditor({super.key, this.identity});

  final Identity? identity;

  @override
  State<IdentityEditor> createState() => _IdentityEditorState();
}

class _IdentityEditorState extends State<IdentityEditor> {
  final _services = Services.instance;
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.identity?.label);
  late final _user = TextEditingController(text: widget.identity?.username);
  late final _pass = TextEditingController(text: widget.identity?.password);
  late String? _keyId = widget.identity?.sshKeyId;

  @override
  void dispose() {
    for (final c in [_label, _user, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    await _services.identities.save(
      Identity(
        id: widget.identity?.id ?? '',
        label: _label.text.trim(),
        username: _user.text.trim(),
        password: _pass.text.isEmpty ? null : _pass.text,
        sshKeyId: _keyId,
      ),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) =>
        v == null || v.trim().isEmpty ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(widget.identity == null ? 'New identity' : 'Edit identity'),
        actions: [
          IconButton(
            key: const Key('saveIdentity'),
            tooltip: 'Save',
            icon: const Icon(Icons.check_rounded),
            onPressed: _save,
          ),
        ],
      ),
      body: PageFrame(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TxFormCard(
                children: [
                  TextFormField(
                    key: const Key('identityLabel'),
                    controller: _label,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: required,
                  ),
                  TextFormField(
                    key: const Key('identityUser'),
                    controller: _user,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: required,
                  ),
                  TextFormField(
                    controller: _pass,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                  TxChooserRow(
                    icon: Icons.key_rounded,
                    label: 'Key',
                    value: _keyId == null
                        ? null
                        : _services.keys.get(_keyId!)?.label,
                    onClear: () => setState(() => _keyId = null),
                    onTap: () async {
                      final id = await chooseOne(
                        context,
                        title: 'Select key',
                        current: _keyId,
                        options: [
                          for (final k in _services.keys.list())
                            (k.id, k.label),
                        ],
                        emptyText: 'No keys yet.',
                      );
                      if (id != null) {
                        setState(() => _keyId = id == chooseNone ? null : id);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

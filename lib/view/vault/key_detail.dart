import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/key_tools.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/save_guard.dart';

/// Key detail: name, fingerprint, public key (copyable).
class KeyDetail extends StatefulWidget {
  const KeyDetail({super.key, required this.sshKey});

  final SshKey sshKey;

  @override
  State<KeyDetail> createState() => _KeyDetailState();
}

class _KeyDetailState extends State<KeyDetail> with SaveGuard<KeyDetail> {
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
  Widget build(BuildContext context) => guardPop(_editor(context));

  Widget _editor(BuildContext context) {
    final k = widget.sshKey;
    final b = context.b;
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
            onPressed: saving ? null : () => guardedSave(_save),
          ),
        ],
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EditorSection(
              children: [
                Row(
                  children: [
                    const BIconTile(icon: Icons.key_rounded, size: 48),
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
                            style: TextStyle(
                              color: b.fg3Text,
                              fontFamily: AppFont.mono,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                TextField(
                  key: const Key('keyDetailName'),
                  controller: _name,
                  onChanged: (_) => markEdited(),
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                if (k.publicKey != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Public key',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: b.fg2),
                  ),
                  SelectableText(
                    k.publicKey!,
                    style: const TextStyle(
                      fontFamily: AppFont.mono,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  BButton(
                    expand: true,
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
                    icon: Icons.copy_rounded,
                    label: 'Copy public key',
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

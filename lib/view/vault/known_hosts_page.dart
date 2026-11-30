import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Label of the saved host this key belongs to, else the key type.
String _hostLabel(KnownHost k) {
  final i = k.hostPort.lastIndexOf(':');
  final address = i > 0 ? k.hostPort.substring(0, i) : k.hostPort;
  for (final h in Services.instance.hosts.list()) {
    if (h.address == address && h.label.isNotEmpty) {
      return h.label;
    }
  }
  return k.keyType;
}

/// Trusted host keys (Vault > Known hosts): address, key type and the SHA256
/// fingerprint; delete moves the entry to Recently deleted.
class KnownHostsPage extends StatelessWidget {
  const KnownHostsPage({super.key, this.showBack = true});

  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    return EntryListPage(
      title: 'Known hosts',
      showBack: showBack,
      deleteNoun: 'known host',
      searchHint: 'Search known hosts',
      entries: () => [
        for (final k in s.knownHosts.list())
          ListEntry(
            id: k.id,
            title: k.hostPort,
            subtitle: _hostLabel(k),
            subtitleIcon: Icons.fingerprint_rounded,
            searchText: k.fingerprint,
            leading: const TxIconTile(icon: Icons.fingerprint_rounded),
            updatedAt: s.store.get(k.id)?.updatedAt ?? 0,
            onOpen: (ctx) => pushPage<void>(ctx, KnownHostDetail(known: k)),
            delete: () => s.knownHosts.delete(k.id),
            restore: () => s.store.restore(k.id),
          ),
      ],
      changes: [s.knownHosts.watch()],
      empty: (ctx) => const EmptyState(
        icon: Icons.fingerprint_rounded,
        title: 'No known hosts',
        text: 'A host key is saved here the first time you trust a server.',
      ),
    );
  }
}

class KnownHostDetail extends StatelessWidget {
  const KnownHostDetail({super.key, required this.known});

  final KnownHost known;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final tx = context.tx;
    final users = [
      for (final h in s.hosts.list())
        if (known.hostPort == '${h.address}:${h.port}') h.label,
    ];
    Widget field(String label, String value, {bool mono = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tx.muted),
          ),
          SelectableText(
            value,
            style: mono ? const TextStyle(fontFamily: 'JetBrainsMono') : null,
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Known host'),
        actions: [
          IconButton(
            tooltip: 'Copy fingerprint',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: known.fingerprint)),
          ),
          IconButton(
            key: const Key('deleteKnownHost'),
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await s.knownHosts.delete(known.id);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TxFormCard(
              children: [
                field('Address', known.hostPort),
                field('Key type', known.keyType),
                field('Fingerprint', known.fingerprint, mono: true),
                if (users.isNotEmpty) field('Hosts using it', users.join(', ')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

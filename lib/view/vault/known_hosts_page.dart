import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/helpers.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_icon_tile.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Label of the first saved host with each address.
Map<String, String> _hostLabels() => {
  for (final h in Services.instance.hosts.list().reversed)
    if (h.label.isNotEmpty) h.address: h.label,
};

/// Label of the saved host this key belongs to, else the key type.
String _hostLabel(KnownHost k, Map<String, String> labels) {
  final i = k.hostPort.lastIndexOf(':');
  final address = i > 0 ? k.hostPort.substring(0, i) : k.hostPort;
  return labels[address] ?? k.keyType;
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
      deleteMany: s.store.deleteAll,
      searchHint: 'Search known hosts',
      entries: () {
        final labels = _hostLabels();
        return [
          for (final k in s.knownHosts.list())
            ListEntry(
              id: k.id,
              title: k.hostPort,
              mono: true,
              subtitle: _hostLabel(k, labels),
              subtitleIcon: Icons.fingerprint_rounded,
              searchText: k.fingerprint,
              leading: const BIconTile(icon: Icons.fingerprint_rounded, size: 30),
              updatedAt: s.store.get(k.id)?.updatedAt ?? 0,
              onOpen: (ctx) => pushPage<void>(ctx, KnownHostDetail(known: k)),
              delete: () => s.knownHosts.delete(k.id),
              restore: () => s.store.restore(k.id),
            ),
        ];
      },
      changes: [s.knownHosts.watch()],
      empty: (ctx) => const BEmptyState(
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
    final b = context.b;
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
            ).textTheme.bodySmall?.copyWith(color: b.fg3Text),
          ),
          SelectableText(
            value,
            style: mono ? const TextStyle(fontFamily: AppFont.mono) : null,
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
              final ok = await showConfirmDialog(
                context,
                title: 'Remove known host?',
                message:
                    'The saved fingerprint is forgotten and the host key is '
                    'checked again on the next connection. It can be restored '
                    'from Recently deleted.',
                confirmLabel: 'Remove',
              );
              if (!ok || !context.mounted) {
                return;
              }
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
          padding: const EdgeInsets.all(AppSpace.screen),
          children: [
            BPanel(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s18,
                vertical: AppSpace.s8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  field('Address', known.hostPort, mono: true),
                  field('Key type', known.keyType),
                  field('Fingerprint', known.fingerprint, mono: true),
                  if (users.isNotEmpty)
                    field('Hosts using it', users.join(', ')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

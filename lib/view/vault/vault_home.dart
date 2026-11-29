import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/hosts_page.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/known_hosts_page.dart';
import 'package:termiux/view/vault/logs_page.dart';
import 'package:termiux/view/vault/page_frame.dart';
import 'package:termiux/view/vault/snippet_pages.dart';

/// The Vault tab (phones): one row per area with its count.
class VaultHome extends StatefulWidget {
  const VaultHome({super.key, this.onOpenSettings});

  /// Taps on the sync (cloud) button in the app bar.
  final VoidCallback? onOpenSettings;

  @override
  State<VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<VaultHome> {
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    final s = Services.instance;
    for (final w in [
      s.hosts.watch(),
      s.keys.watch(),
      s.identities.watch(),
      s.forwards.watch(),
      s.snippets.watch(),
      s.knownHosts.watch(),
    ]) {
      _subs.add(w.listen((_) => mounted ? setState(() {}) : null));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final tx = context.tx;
    final rows =
        <
          ({
            IconData icon,
            String label,
            int? count,
            Widget Function() page,
            String key,
          })
        >[
          (
            icon: Icons.dns_rounded,
            label: 'Hosts',
            count: s.hosts.list().length,
            page: () => const HostsPage(),
            key: 'hosts',
          ),
          (
            icon: Icons.key_rounded,
            label: 'Keychain',
            count: s.keys.list().length + s.identities.list().length,
            page: () => const KeychainPage(),
            key: 'keychain',
          ),
          (
            icon: Icons.arrow_forward_rounded,
            label: 'Port forwarding',
            count: s.forwards.list().length,
            page: () => const ForwardsPage(),
            key: 'forwards',
          ),
          (
            icon: Icons.data_object_rounded,
            label: 'Snippets',
            count: s.snippets.list().length,
            page: () => const SnippetsPage(),
            key: 'snippets',
          ),
          (
            icon: Icons.fingerprint_rounded,
            label: 'Known hosts',
            count: s.knownHosts.list().length,
            page: () => const KnownHostsPage(),
            key: 'knownhosts',
          ),
          (
            icon: Icons.history_rounded,
            label: 'Logs',
            count: null,
            page: () => const LogsPage(),
            key: 'logs',
          ),
        ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault'),
        actions: [
          IconButton(
            key: const Key('vaultSync'),
            tooltip: 'Backup and sync',
            icon: const Icon(Icons.cloud_off_outlined),
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.all(Tx.gutter),
          children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TxTile(
                  key: Key('vaultRow_${r.key}'),
                  leading: TxIconTile(icon: r.icon),
                  title: r.label,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (r.count != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Text(
                            '${r.count}',
                            style: TextStyle(color: tx.muted),
                          ),
                        ),
                      Icon(Icons.chevron_right_rounded, color: tx.hint),
                    ],
                  ),
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => r.page())),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

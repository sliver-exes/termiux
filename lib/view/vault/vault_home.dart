import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_row.dart';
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

  /// Termius hides the count of an empty area.
  static int? _count(int n) => n == 0 ? null : n;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final b = context.b;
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
            count: _count(s.forwards.list().length),
            page: () => const ForwardsPage(),
            key: 'forwards',
          ),
          (
            icon: Icons.data_object_rounded,
            label: 'Snippets',
            count: _count(s.snippets.list().length),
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
            icon: Icons.watch_later_rounded,
            label: 'Logs',
            count: null,
            page: () => const LogsPage(),
            key: 'logs',
          ),
        ];
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 20, color: b.fg),
            const SizedBox(width: AppSpace.s8),
            const Text('Vault'),
          ],
        ),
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
          padding: const EdgeInsets.only(top: AppSpace.s8, bottom: 16),
          children: [
            for (final r in rows)
              BRow(
                key: Key('vaultRow_${r.key}'),
                leading: Icon(r.icon),
                title: r.label,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (r.count != null)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.s4),
                        child: Text(
                          '${r.count}',
                          style: TextStyle(
                            fontFamily: AppFont.mono,
                            fontSize: 12,
                            color: b.fg3Text,
                          ),
                        ),
                      ),
                    Icon(Icons.chevron_right_rounded, size: 20, color: b.fg3),
                  ],
                ),
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => r.page())),
              ),
          ],
        ),
      ),
    );
  }
}

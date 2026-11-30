import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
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
  static const _titleLeft = 157.3;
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
    final tx = context.tx;
    final light = Theme.of(context).brightness == Brightness.light;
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
            icon: Icons.storage_rounded,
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
        titleSpacing: 0,
        title: Align(
          alignment: Alignment.centerLeft,
          // Termius centres the lock-up on the screen: icon at 157 dp, the
          // title at 187 dp.
          child: Padding(
            padding: const EdgeInsets.only(left: _titleLeft),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 20, color: tx.text),
                const SizedBox(width: 10),
                const Text('Vault', style: TextStyle(letterSpacing: -0.9)),
                IconButton(
                  key: const Key('vaultSync'),
                  tooltip: 'Backup and sync',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 36,
                  ),
                  icon: const Icon(Icons.cloud_off_outlined),
                  onPressed: widget.onOpenSettings,
                ),
              ],
            ),
          ),
        ),
      ),
      body: PageFrame(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14.9, 22.5, 14.9, 16),
          children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 1.9),
                child: Material(
                  color: light ? Tx.lightGrey7 : tx.card,
                  borderRadius: BorderRadius.circular(Tx.radiusRow),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('vaultRow_${r.key}'),
                    onTap: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => r.page())),
                    child: SizedBox(
                      height: 60,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Icon(r.icon, size: 20.2, color: tx.text),
                            const SizedBox(width: 9.9),
                            Expanded(
                              child: Text(
                                r.label,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.w400),
                              ),
                            ),
                            if (r.count != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Text(
                                  '${r.count}',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: tx.muted,
                                        fontWeight: FontWeight.w400,
                                      ),
                                ),
                              ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 24,
                              color: tx.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

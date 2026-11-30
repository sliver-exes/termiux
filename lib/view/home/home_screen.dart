import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/settings/settings_screen.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/hosts_page.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/known_hosts_page.dart';
import 'package:termiux/view/vault/logs_page.dart';
import 'package:termiux/view/vault/snippet_pages.dart';
import 'package:termiux/view/vault/vault_home.dart';

/// True when the shell should use the left sidebar: the window is at least
/// [Tx.sidebarBreakpoint] wide, or the platform is Linux desktop.
bool useSidebarLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= Tx.sidebarBreakpoint ||
    defaultTargetPlatform == TargetPlatform.linux;

/// The navigation shell. Phones: bottom navigation with Vaults, Connections
/// and Settings (the Vaults tab has its own navigator, so the bar stays
/// visible while drilling into hosts, keys, ...). Wide windows and Linux: a
/// left sidebar with the same sections, the vault areas listed under Vault.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _Section {
  hosts('Hosts', Icons.dns_rounded),
  keychain('Keychain', Icons.key_rounded),
  forwards('Port forwarding', Icons.arrow_forward_rounded),
  snippets('Snippets', Icons.data_object_rounded),
  knownHosts('Known hosts', Icons.fingerprint_rounded),
  logs('Logs', Icons.history_rounded),
  connections('Connections', Icons.terminal_rounded),
  settings('Settings', Icons.settings_rounded);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _HomeScreenState extends State<HomeScreen> {
  var _tab = 0; // phone: 0 Vaults, 1 Connections, 2 Settings
  var _section = _Section.hosts; // sidebar
  final _vaultNav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    SessionManager.instance.openConnectionsRequests.addListener(_showConnections);
  }

  @override
  void dispose() {
    SessionManager.instance.openConnectionsRequests.removeListener(
      _showConnections,
    );
    super.dispose();
  }

  void _showConnections() => setState(() {
    _tab = 1;
    _section = _Section.connections;
  });

  Widget _page(_Section s) => switch (s) {
    _Section.hosts => const HostsPage(showBack: false),
    _Section.keychain => const KeychainPage(showBack: false),
    _Section.forwards => const ForwardsPage(showBack: false),
    _Section.snippets => const SnippetsPage(showBack: false),
    _Section.knownHosts => const KnownHostsPage(showBack: false),
    _Section.logs => const LogsPage(),
    _Section.connections => const ConnectionsTab(),
    _Section.settings => const SettingsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    return useSidebarLayout(context) ? _sidebar(context) : _bottomNav(context);
  }

  /// Live session count on the Connections icon; hidden at zero.
  Widget _sessionBadge(Widget icon) => ListenableBuilder(
    listenable: SessionManager.instance,
    builder: (context, _) {
      final n = SessionManager.instance.sessions
          .where((s) => s.status != SessionStatus.closed)
          .length;
      return Badge(
        key: const Key('sessionBadge'),
        isLabelVisible: n > 0,
        label: Text('$n'),
        child: icon,
      );
    },
  );

  Widget _bottomNav(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          NavigatorPopHandler(
            onPopWithResult: (_) => _vaultNav.currentState?.maybePop(),
            child: Navigator(
              key: _vaultNav,
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) =>
                    VaultHome(onOpenSettings: () => setState(() => _tab = 2)),
              ),
            ),
          ),
          const ConnectionsTab(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded),
            label: 'Vaults',
          ),
          NavigationDestination(
            icon: _sessionBadge(const Icon(Icons.terminal_rounded)),
            label: 'Connections',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final tx = context.tx;
    Widget item(_Section s) {
      final selected = s == _section;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Material(
          color: selected ? tx.fab : Colors.transparent,
          borderRadius: BorderRadius.circular(Tx.radiusMedium),
          child: InkWell(
            key: Key('sidebar_${s.name}'),
            borderRadius: BorderRadius.circular(Tx.radiusMedium),
            onTap: () => setState(() => _section = s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(s.icon, size: 20, color: selected ? tx.fabFg : tx.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: selected ? tx.fabFg : tx.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 16, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: tx.muted,
        ),
      ),
    );

    return Scaffold(
      body: Row(
        children: [
          Container(
            key: const Key('sidebar'),
            width: Tx.sidebarWidth,
            color: tx.card,
            child: SafeArea(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 16, 4),
                    child: Row(
                      children: [
                        Icon(Icons.terminal_rounded, color: tx.accent),
                        const SizedBox(width: 10),
                        Text(
                          'Termiux',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  heading('Vault'),
                  for (final s in _Section.values.take(6)) item(s),
                  heading('Sessions'),
                  item(_Section.connections),
                  heading('App'),
                  item(_Section.settings),
                ],
              ),
            ),
          ),
          VerticalDivider(width: 1, color: tx.border),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(_section),
              child: _page(_section),
            ),
          ),
        ],
      ),
    );
  }
}

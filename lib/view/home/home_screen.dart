import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_nav_bar.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/settings/settings_screen.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/hosts_page.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/known_hosts_page.dart';
import 'package:termiux/view/vault/logs_page.dart';
import 'package:termiux/view/vault/snippet_pages.dart';
import 'package:termiux/view/vault/vault_home.dart';

/// Width from which the shell switches from bottom navigation to a sidebar.
const _sidebarBreakpoint = 900.0;

/// Width of the left sidebar.
const _sidebarWidth = 220.0;

/// True when the shell should use the left sidebar: the window is at least
/// [_sidebarBreakpoint] wide, or the platform is Linux desktop.
bool useSidebarLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= _sidebarBreakpoint ||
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
  // Tabs and sections are built on first visit and then kept alive, so a tap
  // never discards a page's state and nothing is built before it is shown.
  final _visitedTabs = <int>{0};
  final _visitedSections = <_Section>{_Section.hosts};
  final _vaultNav = GlobalKey<NavigatorState>();
  late final _vaultObserver = _VaultStackObserver(_syncVaultCanPop);
  var _vaultCanPop = false;

  @override
  void initState() {
    super.initState();
    SessionManager.instance.openConnectionsRequests.addListener(
      _showConnections,
    );
  }

  @override
  void dispose() {
    SessionManager.instance.openConnectionsRequests.removeListener(
      _showConnections,
    );
    super.dispose();
  }

  /// Whether the Vaults navigator has a page to unwind. Read after the
  /// navigator changed (a frame later, never during build).
  void _syncVaultCanPop() {
    final can = _vaultNav.currentState?.canPop() ?? false;
    if (mounted && can != _vaultCanPop) {
      setState(() => _vaultCanPop = can);
    }
  }

  void _showConnections() => setState(() {
    _tab = 1;
    _visitedTabs.add(1);
    _section = _Section.connections;
    _visitedSections.add(_Section.connections);
  });

  void _selectTab(int i) => setState(() {
    _tab = i;
    _visitedTabs.add(i);
  });

  void _selectSection(_Section s) => setState(() {
    _section = s;
    _visitedSections.add(s);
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

  /// Live session count on the Connections icon; hidden at zero. Only this
  /// badge listens to the session manager.
  static const _sessionBadge = _SessionBadge();

  Widget _bottomNav(BuildContext context) {
    // Back on Connections or Settings selects Vaults first; the Vaults
    // navigator only handles back while its tab is showing and has a page
    // to unwind. On Vaults at its root canPop is true, so the system back
    // gesture previews leaving the app.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _selectTab(0);
        }
      },
      child: _bottomNavScaffold(context),
    );
  }

  Widget _bottomNavScaffold(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          NavigatorPopHandler(
            enabled: _tab == 0 && _vaultCanPop,
            onPopWithResult: (_) => _vaultNav.currentState?.maybePop(),
            child: Navigator(
              key: _vaultNav,
              observers: [_vaultObserver],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => VaultHome(onOpenSettings: () => _selectTab(2)),
              ),
            ),
          ),
          if (_visitedTabs.contains(1))
            const ConnectionsTab()
          else
            const SizedBox.shrink(),
          if (_visitedTabs.contains(2))
            const SettingsScreen()
          else
            const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: BNavBar(
        selectedIndex: _tab,
        onSelected: _selectTab,
        items: const [
          BNavItem(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded),
            label: 'Vaults',
          ),
          BNavItem(icon: _sessionBadge, label: 'Connections'),
          BNavItem(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final b = context.b;
    const sections = _Section.values;
    return Scaffold(
      body: Row(
        children: [
          Container(
            key: const Key('sidebar'),
            width: _sidebarWidth,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: b.line)),
            ),
            child: Material(
              color: b.bg,
              child: SafeArea(
                child: ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.s18,
                        AppSpace.s24,
                        AppSpace.s18,
                        AppSpace.s8,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.terminal_rounded, color: b.accentText),
                          const SizedBox(width: 10),
                          Text(
                            'Termiux',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const _SidebarHeading('Vault'),
                    for (final s in sections.take(6))
                      _SidebarItem(
                        section: s,
                        selected: s == _section,
                        onTap: _selectSection,
                      ),
                    const _SidebarHeading('Sessions'),
                    _SidebarItem(
                      section: _Section.connections,
                      selected: _section == _Section.connections,
                      onTap: _selectSection,
                    ),
                    const _SidebarHeading('App'),
                    _SidebarItem(
                      section: _Section.settings,
                      selected: _section == _Section.settings,
                      onTap: _selectSection,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: sections.indexOf(_section),
              children: [
                for (final s in sections)
                  if (_visitedSections.contains(s))
                    KeyedSubtree(key: ValueKey(s), child: _page(s))
                  else
                    const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reports every change of the Vaults navigator's stack, after the frame.
class _VaultStackObserver extends NavigatorObserver {
  _VaultStackObserver(this._changed);

  final VoidCallback _changed;

  void _notify() => WidgetsBinding.instance.addPostFrameCallback((_) {
    _changed();
  });

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _notify();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _notify();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _notify();
}

class _SessionBadge extends StatelessWidget {
  const _SessionBadge();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: SessionManager.instance,
    builder: (context, _) {
      final n = SessionManager.instance.sessions
          .where((s) => s.status != SessionStatus.closed)
          .length;
      return Badge(
        key: const Key('sessionBadge'),
        isLabelVisible: n > 0,
        label: Text('$n'),
        child: const Icon(Icons.terminal_rounded),
      );
    },
  );
}

class _SidebarHeading extends StatelessWidget {
  const _SidebarHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.s18,
      AppSpace.s18,
      AppSpace.s18,
      AppSpace.s4,
    ),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontFamily: AppFont.mono,
        color: context.b.fg3Text,
      ),
    ),
  );
}

/// One sidebar row: flat, hairline-free, the active one in accent with a 2 px
/// marker on its left edge.
class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final _Section section;
  final bool selected;
  final ValueChanged<_Section> onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final color = selected ? b.accentText : b.fg2;
    return Semantics(
      button: true,
      selected: selected,
      label: section.label,
      excludeSemantics: true,
      onTap: () => onTap(section),
      child: InkWell(
        key: Key('sidebar_${section.name}'),
        onTap: () => onTap(section),
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.hit),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? b.accentSoft : null,
              border: Border(
                left: BorderSide(
                  color: selected ? b.accent : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s18 - 2,
                vertical: AppSpace.s8,
              ),
              child: Row(
                children: [
                  Icon(section.icon, size: 20, color: color),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Text(
                      section.label,
                      style: TextStyle(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected ? b.fg : b.fg2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

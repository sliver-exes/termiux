import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/duplicate_host.dart';
import 'package:termiux/core/ui/os_icons.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/terminal/shortcuts.dart';
import 'package:termiux/core/settings/terminal_behavior.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/session/session_screens.dart';
import 'package:termiux/view/terminal/terminal_pane.dart';
import 'package:termiux/view/vault/snippet_pages.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

/// Opens the tabbed terminal screen on [session]. When it is already open,
/// just selects the tab; an open SFTP screen is swapped for it.
Future<void> showTerminalTabs(BuildContext context, AppSession session) =>
    showSession(context, session);

/// Terminal screen with a tab strip over all open terminal sessions, the
/// top-bar menu (paste saved password, snippets, SFTP, disconnect) and the
/// reconnect banner.
class TerminalTabsScreen extends StatefulWidget {
  const TerminalTabsScreen({super.key});

  @override
  State<TerminalTabsScreen> createState() => _TerminalTabsScreenState();
}

class _TerminalTabsScreenState extends State<TerminalTabsScreen>
    with SessionScreenRegistration {
  @override
  SessionKind get screenKind => SessionKind.terminal;

  final _manager = SessionManager.instance;
  final _behavior = TerminalBehavior();
  bool _showHint = false;

  // First terminal session only: a dismissible line, never shown again.
  Future<void> _maybeShowHint() async {
    try {
      final repo = AppSettingsRepository.instance;
      if (await repo.getTerminalHintSeen()) return;
      await repo.setTerminalHintSeen();
      if (mounted) setState(() => _showHint = true);
    } on Object {
      // No preferences: no hint.
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_maybeShowHint());
    _behavior.attach();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  // Bluetooth/ChromeOS keyboards: Alt+1..9 picks a tab, Ctrl+Shift+T opens
  // one. Copy/paste live in the pane.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    final kb = HardwareKeyboard.instance;
    final hit = terminalShortcutFor(
      e.logicalKey,
      ctrl: kb.isControlPressed,
      shift: kb.isShiftPressed,
      alt: kb.isAltPressed,
    );
    if (hit == null) return false;
    switch (hit.action) {
      case ShortcutAction.newTab:
        unawaited(_newTab());
      case ShortcutAction.selectTab:
        final list = _manager.sessions;
        if (hit.index >= list.length) return false;
        unawaited(showSession(context, list[hit.index]));
      case ShortcutAction.copy || ShortcutAction.paste:
        return false;
    }
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _behavior.release();
    super.dispose();
  }

  AppSession? get _current {
    final list = _manager.terminals;
    if (list.isEmpty) return null;
    return list.firstWhere(
      (s) => s.id == _manager.selectedTerminalId,
      orElse: () => list.last,
    );
  }

  Future<void> _closeTab(AppSession s) async {
    await _manager.close(s);
    if (!mounted || _manager.terminals.isNotEmpty) return;
    final other = _manager.sftps;
    if (other.isNotEmpty) {
      unawaited(showSession(context, other.last));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _reconnect(AppSession s) async {
    await connectSession(context, s.host, SessionKind.terminal, existing: s);
  }

  /// "+" in the tab strip: pick a saved host or type a quick-connect target,
  /// then open a NEW session to it.
  Future<void> _newTab() async {
    final hosts = Services.instance.hosts.list();
    var recent = const <String>[];
    try {
      recent = await AppSettingsRepository.instance.getRecentHostIds();
    } on Object {
      // No recents: plain list.
    }
    if (!mounted) return;
    final picked = await showTxSheet<Host>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => HostPickerSheet(hosts: hosts, recentIds: recent),
    );
    if (picked != null && mounted) {
      await startConnect(context, picked);
    }
  }

  void _pastePassword(AppSession s) {
    final pw = Services.instance.credentials.resolve(s.host).password;
    final msg = ScaffoldMessenger.of(context);
    if (pw == null || pw.isEmpty) {
      msg.showSnackBar(
        const SnackBar(content: Text('No saved password for this host')),
      );
      return;
    }
    s.shell?.write(Uint8List.fromList(utf8.encode(pw)));
  }

  Future<void> _snippets(AppSession s) async {
    final snippets = Services.instance.snippets.list();
    final picked = await showTxSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => snippets.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No snippets yet. Add them in Vaults > Snippets.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('newSnippet'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SnippetEditor(),
                        ),
                      );
                    },
                    child: const Text('New snippet'),
                  ),
                ],
              ),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final sn in snippets)
                  ListTile(
                    key: Key('snippet_${sn.label}'),
                    leading: const TxLeading(Icons.code_rounded),
                    title: Text(sn.label),
                    subtitle: Text(
                      sn.command,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(ctx, sn.command),
                  ),
              ],
            ),
    );
    if (picked != null && s.isLive) {
      s.shell?.write(Uint8List.fromList(utf8.encode('$picked\r')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _manager,
      builder: (context, _) {
        final current = _current;
        if (current == null) {
          return const Scaffold(
            body: EmptyState(
              icon: Icons.terminal_rounded,
              title: 'No open terminals',
              text: 'Open a host from the Vault to start one.',
            ),
          );
        }
        final theme = Theme.of(context);
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _TerminalTopBar(
                  sessions: _manager.sessions,
                  selected: current,
                  onSelect: (s) {
                    if (s.id != current.id) {
                      unawaited(HapticFeedback.selectionClick());
                    }
                    unawaited(showSession(context, s));
                  },
                  onClose: _closeTab,
                  onAdd: () => unawaited(_newTab()),
                  menu: PopupMenuButton<String>(
                    key: const Key('terminalMenu'),
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    onSelected: (v) {
                      switch (v) {
                        case 'password':
                          _pastePassword(current);
                        case 'snippets':
                          unawaited(_snippets(current));
                        case 'sftp':
                          unawaited(
                            openSftp(context, current.host, forceNew: true),
                          );
                        case 'disconnect':
                          unawaited(_closeTab(current));
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'password',
                        child: TxMenuRow(
                          Icons.key_rounded,
                          'Paste saved password',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'snippets',
                        child: TxMenuRow(Icons.code_rounded, 'Snippets'),
                      ),
                      PopupMenuItem(
                        value: 'sftp',
                        child: TxMenuRow(
                          Icons.folder_rounded,
                          'SFTP for this host',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'disconnect',
                        child: TxMenuRow(Icons.link_off_rounded, 'Disconnect'),
                      ),
                    ],
                  ),
                ),
                if (_showHint)
                  Material(
                    key: const Key('terminalHint'),
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Long-press to select text, pinch to zoom.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          IconButton(
                            key: const Key('terminalHintDismiss'),
                            tooltip: 'Dismiss',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _showHint = false),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: TerminalPane(
                    key: ValueKey(current.id),
                    session: current,
                    onReconnect: () => unawaited(_reconnect(current)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One slim (40 dp) top bar for the terminal screen: back, scrollable tab
/// chips (active highlighted, x to close, long-press for a close menu), "+"
/// and the menu. Replaces the old bottom strip so the terminal gets the
/// whole remaining height.
class _TerminalTopBar extends StatelessWidget {
  const _TerminalTopBar({
    required this.sessions,
    required this.selected,
    required this.onSelect,
    required this.onClose,
    required this.onAdd,
    required this.menu,
  });
  final List<AppSession> sessions;
  final AppSession selected;
  final void Function(AppSession) onSelect;
  final void Function(AppSession) onClose;
  final VoidCallback onAdd;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = context.tx.text;
    final muted = context.tx.muted;
    Widget btn(Widget icon, Key key, String tip, VoidCallback onTap) =>
        IconButton(
          key: key,
          tooltip: tip,
          onPressed: onTap,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: icon,
        );
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            btn(
              Icon(Icons.chevron_left_rounded, size: 22, color: fg),
              const Key('tabBack'),
              'Back',
              () => Navigator.maybePop(context),
            ),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [for (final s in sessions) _chip(context, s, fg, muted)],
              ),
            ),
            btn(
              Icon(Icons.add_rounded, size: 22, color: fg),
              const Key('tabAdd'),
              'New session',
              onAdd,
            ),
            SizedBox(width: 36, height: 36, child: menu),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, AppSession s, Color fg, Color muted) {
    final scheme = Theme.of(context).colorScheme;
    final on = s == selected;
    final dot = switch (s.status) {
      SessionStatus.connected => null,
      SessionStatus.connecting => scheme.tertiary,
      _ => scheme.error,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
      child: Material(
        color: on ? scheme.surfaceContainerHighest : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: Key('tab_${s.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => onSelect(s),
          onLongPress: () async {
            final box = context.findRenderObject() as RenderBox?;
            final overlay =
                Overlay.of(context).context.findRenderObject() as RenderBox?;
            if (box == null || overlay == null) return;
            final pos = RelativeRect.fromRect(
              box.localToGlobal(Offset.zero, ancestor: overlay) &
                  const Size(1, 1),
              Offset.zero & overlay.size,
            );
            final v = await showMenu<String>(
              context: context,
              position: pos,
              items: const [
                PopupMenuItem(
                  value: 'close',
                  child: TxMenuRow(Icons.close_rounded, 'Close tab'),
                ),
              ],
            );
            if (v == 'close') onClose(s);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 8),
                if (dot != null) ...[
                  Icon(Icons.circle_rounded, size: 7, color: dot),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: on ? fg : muted,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                InkWell(
                  key: Key('tabClose_${s.id}'),
                  onTap: () => onClose(s),
                  child: SizedBox(
                    width: 26,
                    height: 30,
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: on ? fg : muted,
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
}

/// Strip of session tabs as Termius draws it: a back tile, one chip per
/// session (the selected one filled darker, the others fading out to the
/// left) and a "+" tile. The newest tab sits next to the "+" tile.
class SessionTabStrip extends StatelessWidget {
  const SessionTabStrip({
    super.key,
    required this.sessions,
    required this.selected,
    required this.onSelect,
    required this.onClose,
    required this.onAdd,
    required this.color,
    this.onBack,
  });
  final List<AppSession> sessions;
  final AppSession selected;
  final void Function(AppSession) onSelect;
  final void Function(AppSession) onClose;
  final VoidCallback onAdd;
  final Color color;

  /// Back tile: leaves the session layer without closing anything.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    final tileColor = light
        ? Tx.chipLightPressed
        : scheme.surfaceContainerHighest;
    final idleColor = light ? Tx.chipLight : scheme.surfaceContainerHigh;
    final bar = light ? Tx.lightGrey6 : color;
    final fg = context.tx.text;
    final muted = context.tx.muted;
    Widget square(Widget child, {Key? key, VoidCallback? onTap, String? tip}) =>
        Tooltip(
          message: tip ?? '',
          child: Material(
            key: key,
            color: tileColor,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: SizedBox(width: 29.7, height: 29.3, child: Center(child: child)),
            ),
          ),
        );
    return Material(
      color: bar,
      child: SizedBox(
        height: 50.8,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9.9),
          child: Row(
            children: [
              square(
                Icon(Icons.chevron_left_rounded, size: 14.1, color: fg),
                key: const Key('tabBack'),
                tip: 'Back',
                onTap: onBack ?? () => Navigator.maybePop(context),
              ),
              const SizedBox(width: 11.4),
              Expanded(
                child: ShaderMask(
                  shaderCallback: (r) => LinearGradient(
                    colors: const [
                      Color(0x00ffffff),
                      Color(0xffffffff),
                      Color(0xffffffff),
                    ],
                    stops: [0, 28 / r.width, 1],
                  ).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    children: [
                      for (final s in sessions.reversed)
                        Padding(
                          padding: const EdgeInsets.only(left: 10.7),
                          child: _tab(context, s, idleColor, tileColor, fg, muted),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              square(
                Icon(Icons.add_rounded, size: 20, color: fg),
                key: const Key('tabAdd'),
                tip: 'New session',
                onTap: onAdd,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    AppSession s,
    Color idle,
    Color active,
    Color fg,
    Color muted,
  ) {
    final on = s == selected;
    final dot = switch (s.status) {
      SessionStatus.connected => null,
      SessionStatus.connecting => Theme.of(context).colorScheme.tertiary,
      _ => Theme.of(context).colorScheme.error,
    };
    return Material(
      color: on ? active : idle,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: Key('tab_${s.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelect(s),
        child: SizedBox(
          width: 179,
          height: 29.3,
          child: Row(
            children: [
              const SizedBox(width: 5.3),
              OsTile(
                osId: s.host.osId,
                size: 20,
                fallbackColor: s.isTerminal ? Tx.darkGrey3 : Tx.red,
              ),
              const SizedBox(width: 4.9),
              if (dot != null) ...[
                Icon(Icons.circle_rounded, size: 8, color: dot),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w400,
                    color: on ? fg : muted,
                  ),
                ),
              ),
              InkWell(
                key: Key('tabClose_${s.id}'),
                onTap: () => onClose(s),
                child: Tooltip(
                  message: 'Close tab',
                  child: SizedBox(
                    width: 28,
                    height: 29.3,
                    child: Icon(Icons.close_rounded, size: 14, color: on ? fg : muted),
                  ),
                ),
              ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet for the "+" button: quick-connect field plus saved hosts.
class HostPickerSheet extends StatefulWidget {
  const HostPickerSheet({
    super.key,
    required this.hosts,
    this.recentIds = const [],
  });
  final List<Host> hosts;

  /// Ids of recently connected hosts, newest first; shown on top.
  final List<String> recentIds;

  @override
  State<HostPickerSheet> createState() => _HostPickerSheetState();
}

class _HostPickerSheetState extends State<HostPickerSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _quick() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final t = parseQuickConnect(text);
    final host = t == null
        ? Host(label: text, address: text)
        : Host(
            label: t.host,
            address: t.host,
            port: t.port,
            username: t.username,
          );
    final dup = findDuplicateHost(
      widget.hosts,
      address: host.address,
      port: host.port,
      username: host.username,
    );
    if (dup != null) {
      final choice = await askDuplicateHost(context, dup);
      if (!mounted || choice == null) return;
      if (choice == DuplicateChoice.openExisting) {
        Navigator.pop(context, dup);
        return;
      }
    }
    if (mounted) Navigator.pop(context, host);
  }

  Widget _tile(Host h) => ListTile(
    key: Key('tabHost_${h.id}'),
    leading: const TxLeading(Icons.dns_rounded),
    title: Text(h.label),
    subtitle: Text(
      '${h.username.isEmpty ? '' : '${h.username}@'}'
      '${h.address}',
    ),
    // Saved credentials are used by the connect flow: one tap connects.
    onTap: () => Navigator.pop(context, h),
  );

  @override
  Widget build(BuildContext context) {
    final byId = {for (final h in widget.hosts) h.id: h};
    final recent = [
      for (final id in widget.recentIds)
        if (byId[id] != null) byId[id]!,
    ];
    final rest = [
      for (final h in widget.hosts)
        if (!widget.recentIds.contains(h.id)) h,
    ];
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('tabQuickField'),
                controller: _controller,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _quick(),
                decoration: InputDecoration(
                  labelText: 'Type IP address or hostname',
                  suffixIcon: IconButton(
                    key: const Key('tabQuickGo'),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: _quick,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (recent.isNotEmpty)
                    const Padding(
                      key: Key('tabRecentHeader'),
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Text('Recent'),
                    ),
                  for (final h in recent) _tile(h),
                  for (final h in rest) _tile(h),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

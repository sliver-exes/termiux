import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/quick_connect.dart';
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

  @override
  void initState() {
    super.initState();
    _behavior.attach();
  }

  @override
  void dispose() {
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
    final picked = await showModalBottomSheet<Host>(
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
    final picked = await showModalBottomSheet<String>(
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
                    leading: const Icon(Icons.code),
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
          return const Scaffold(body: Center(child: Text('No open terminals')));
        }
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: Text(current.title),
            actions: [
              PopupMenuButton<String>(
                key: const Key('terminalMenu'),
                onSelected: (v) {
                  switch (v) {
                    case 'password':
                      _pastePassword(current);
                    case 'snippets':
                      unawaited(_snippets(current));
                    case 'sftp':
                      unawaited(openSftp(context, current.host, forceNew: true));
                    case 'disconnect':
                      unawaited(_closeTab(current));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'password',
                    child: Text('Paste saved password'),
                  ),
                  PopupMenuItem(value: 'snippets', child: Text('Snippets')),
                  PopupMenuItem(
                    value: 'sftp',
                    child: Text('SFTP for this host'),
                  ),
                  PopupMenuItem(value: 'disconnect', child: Text('Disconnect')),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                SessionTabStrip(
                  sessions: _manager.sessions,
                  selected: current,
                  onSelect: (s) => unawaited(showSession(context, s)),
                  onClose: _closeTab,
                  onAdd: () => unawaited(_newTab()),
                  color: theme.colorScheme.surfaceContainerHigh,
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

class SessionTabStrip extends StatelessWidget {
  const SessionTabStrip({
    super.key,
    required this.sessions,
    required this.selected,
    required this.onSelect,
    required this.onClose,
    required this.onAdd,
    required this.color,
  });
  final List<AppSession> sessions;
  final AppSession selected;
  final void Function(AppSession) onSelect;
  final void Function(AppSession) onClose;
  final VoidCallback onAdd;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: color,
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final s in sessions)
                    InkWell(
                      key: Key('tab_${s.id}'),
                      onTap: () => onSelect(s),
                      child: Container(
                        padding: const EdgeInsets.only(left: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              width: 2,
                              color: s == selected
                                  ? scheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              s.isTerminal
                                  ? Icons.terminal
                                  : Icons.folder_open,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: switch (s.status) {
                                SessionStatus.connected => scheme.primary,
                                SessionStatus.connecting => scheme.tertiary,
                                _ => scheme.error,
                              },
                            ),
                            const SizedBox(width: 6),
                            Text(
                              s.title,
                              style: TextStyle(
                                fontWeight: s == selected
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            IconButton(
                              key: Key('tabClose_${s.id}'),
                              visualDensity: VisualDensity.compact,
                              iconSize: 16,
                              tooltip: 'Close tab',
                              icon: const Icon(Icons.close),
                              onPressed: () => onClose(s),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: const Key('tabAdd'),
              tooltip: 'New session',
              icon: const Icon(Icons.add),
              onPressed: onAdd,
            ),
          ],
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

  void _quick() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final t = parseQuickConnect(text);
    Navigator.pop(
      context,
      t == null
          ? Host(label: text, address: text)
          : Host(
              label: t.host,
              address: t.host,
              port: t.port,
              username: t.username,
            ),
    );
  }

  Widget _tile(Host h) => ListTile(
    key: Key('tabHost_${h.id}'),
    leading: const Icon(Icons.dns_rounded),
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
                    icon: const Icon(Icons.arrow_forward),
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

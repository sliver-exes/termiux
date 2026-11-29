import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/terminal/terminal_pane.dart';

/// Opens the tabbed terminal screen on [session]. When it is already open,
/// just selects the tab.
Future<void> showTerminalTabs(BuildContext context, AppSession session) async {
  final manager = SessionManager.instance;
  if (manager.terminalScreenOpen) {
    manager.selectTerminal(session);
    return;
  }
  manager.terminalScreenOpen = true;
  manager.selectTerminal(session);
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const TerminalTabsScreen()));
  manager.terminalScreenOpen = false;
}

/// Terminal screen with a tab strip over all open terminal sessions, the
/// top-bar menu (paste saved password, snippets, SFTP, disconnect) and the
/// reconnect banner.
class TerminalTabsScreen extends StatefulWidget {
  const TerminalTabsScreen({super.key});

  @override
  State<TerminalTabsScreen> createState() => _TerminalTabsScreenState();
}

class _TerminalTabsScreenState extends State<TerminalTabsScreen> {
  final _manager = SessionManager.instance;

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
    if (mounted && _manager.terminals.isEmpty) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _reconnect(AppSession s) async {
    await connectSession(context, s.host, SessionKind.terminal, existing: s);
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
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No snippets yet. Add them in the Snippets tab.'),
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
                      unawaited(openSftp(context, current.host));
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
                _TabStrip(
                  sessions: _manager.terminals,
                  selected: current,
                  onSelect: _manager.selectTerminal,
                  onClose: _closeTab,
                  onAdd: () => unawaited(startConnect(context, current.host)),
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

class _TabStrip extends StatelessWidget {
  const _TabStrip({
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
              tooltip: 'New tab on this host',
              icon: const Icon(Icons.add),
              onPressed: onAdd,
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/core/settings/terminal_behavior.dart';
import 'package:termiux/core/terminal/shortcuts.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/session/session_screens.dart';
import 'package:termiux/view/session/session_top_bar.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/terminal/host_picker_sheet.dart';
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
    final picked = await showBSheet<Host>(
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
    final picked = await showBSheet<String>(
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
          // A few snippets shrink to their height; a long list is lazy and
          // fills the sheet.
          : ListView.builder(
              shrinkWrap: snippets.length <= 8,
              itemCount: snippets.length,
              itemBuilder: (_, i) {
                final sn = snippets[i];
                return BRow(
                  key: Key('snippet_${sn.label}'),
                  leading: const Icon(Icons.code_rounded),
                  title: sn.label,
                  subtitle: sn.command,
                  onTap: () => Navigator.pop(ctx, sn.command),
                );
              },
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
            body: BEmptyState(
              icon: Icons.terminal_rounded,
              title: 'No open terminals',
              text: 'Open a host from the Vault to start one.',
            ),
          );
        }
        return Scaffold(
          // The pane lays the terminal out once per keyboard open/close itself.
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                SessionTopBar(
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
                        child: BMenuRow(
                          Icons.key_rounded,
                          'Paste saved password',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'snippets',
                        child: BMenuRow(Icons.code_rounded, 'Snippets'),
                      ),
                      PopupMenuItem(
                        value: 'sftp',
                        child: BMenuRow(
                          Icons.folder_rounded,
                          'SFTP for this host',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'disconnect',
                        child: BMenuRow(Icons.link_off_rounded, 'Disconnect'),
                      ),
                    ],
                  ),
                ),
                if (_showHint)
                  _TerminalHint(
                    onDismiss: () => setState(() => _showHint = false),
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

/// One-time hint under the tab strip: flat surface, hairline underneath.
class _TerminalHint extends StatelessWidget {
  const _TerminalHint({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Material(
      key: const Key('terminalHint'),
      color: b.surf,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: b.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpace.screen),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Long-press to select text, pinch to zoom.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall!.copyWith(color: b.fg2),
                ),
              ),
              IconButton(
                key: const Key('terminalHintDismiss'),
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 18, color: b.fg2),
                onPressed: onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

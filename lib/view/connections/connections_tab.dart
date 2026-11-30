import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:termiux/core/ui/os_icons.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/session/session_kind_icon.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';
import 'package:xterm/xterm.dart' show BufferRangeLine, CellOffset;

/// Open sessions (terminal and SFTP): tap to go back to one, close it, or
/// reconnect a dropped one.
class ConnectionsTab extends StatelessWidget {
  const ConnectionsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = SessionManager.instance;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Center(
              child: Text(
                'Connections',
                style: Theme.of(context).appBarTheme.titleTextStyle,
              ),
            ),
          ),
          const _QuickConnectBar(),
          Expanded(child: _body(context, manager)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, SessionManager manager) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final sessions = manager.sessions;
        return AnimatedSwitcher(
          duration: txDuration(context, 150),
          child: sessions.isEmpty
              ? const EmptyState(
                  key: ValueKey('empty'),
                  icon: Icons.power_off_rounded,
                  title: 'No open connections',
                  text:
                      'Open a host from the Vault to start a terminal or SFTP session.',
                )
              : ListView.builder(
                  key: const ValueKey('list'),
                  padding: const EdgeInsets.only(top: 26.9, bottom: 16),
                  itemCount: sessions.length,
                  itemBuilder: (ctx, i) => _SessionTile(
                    key: ValueKey(sessions[i].id),
                    session: sessions[i],
                  ),
                ),
        );
      },
    );
  }
}

/// "Search or ssh user@hostname -p port" pill with a Connect action.
class _QuickConnectBar extends StatefulWidget {
  const _QuickConnectBar();

  @override
  State<_QuickConnectBar> createState() => _QuickConnectBarState();
}

class _QuickConnectBarState extends State<_QuickConnectBar> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _connect() {
    final t = parseQuickConnect(_text.text);
    if (t == null) {
      return;
    }
    unawaited(
      startConnect(
        context,
        Host(
          label: t.host,
          address: t.host,
          port: t.port,
          username: t.username,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final theme = Theme.of(context);
    return TxCard(
      key: const Key('quickConnectBar'),
      fill: TxFill.variant,
      radius: 22,
      height: 44,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      padding: const EdgeInsets.only(left: 1, right: 9),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _connect(),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: 'Search or "ssh user@hostname -p port"',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: tx.muted,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ),
          GestureDetector(
            onTap: _connect,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Connect',
                style: theme.textTheme.bodyMedium?.copyWith(color: tx.muted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionTile extends StatefulWidget {
  const _SessionTile({super.key, required this.session});
  final AppSession session;

  @override
  State<_SessionTile> createState() => _SessionTileState();
}

const _previewStyle = TextStyle(
  fontFamily: 'UbuntuMono',
  fontSize: 12,
  height: 1.4,
  color: Tx.green,
);

class _SessionTileState extends State<_SessionTile> {
  AppSession get session => widget.session;
  Timer? _throttle;
  bool _dirty = false;
  final _text = ValueNotifier<String>('');

  @override
  void initState() {
    super.initState();
    _text.value = _snapshot();
    if (session.isTerminal) session.terminal.addListener(_onOutput);
  }

  @override
  void dispose() {
    if (session.isTerminal) session.terminal.removeListener(_onOutput);
    _throttle?.cancel();
    _text.dispose();
    super.dispose();
  }

  // Output arrives in bursts: refresh the text at most 4 times a second.
  void _onOutput() {
    if (_throttle?.isActive ?? false) {
      _dirty = true;
      return;
    }
    _refresh();
    _throttle = Timer(const Duration(milliseconds: 250), () {
      if (_dirty) {
        _dirty = false;
        _refresh();
      }
    });
  }

  void _refresh() {
    if (!mounted) return;
    final t = _snapshot();
    // Only the preview text repaints; the card around it is not rebuilt.
    _text.value = t;
  }

  Future<void> _open(BuildContext context) async {
    if (session.isTerminal) {
      await showTerminalTabs(context, session);
    } else if (session.sftp != null) {
      await showSftpSession(context, session);
    }
  }

  /// The last non-empty lines of the screen, read from the session's own
  /// buffer: no platform view, works while the pane is not mounted.
  String _snapshot() {
    if (!session.isTerminal) return '';
    final b = session.terminal.buffer;
    final start = b.height > 40 ? b.height - 40 : 0;
    final lines = b
        .getText(
          BufferRangeLine(
            CellOffset(0, start),
            CellOffset(b.viewWidth - 1, b.height - 1),
          ),
        )
        .split('\n')
        .map((l) => l.trimRight())
        .toList();
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines.skip(lines.length > 9 ? lines.length - 9 : 0).join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final tx = context.tx;
    final s = session;
    final theme = Theme.of(context);
    final terminal = s.isTerminal;
    final dropped = s.status == SessionStatus.dropped;
    final extra = switch (s.status) {
      SessionStatus.connected => '',
      SessionStatus.connecting => '  ·  Connecting',
      SessionStatus.dropped => '  ·  Dropped',
      SessionStatus.closed => '  ·  Closed',
    };
    final dark = terminal;
    final titleColor = dark ? Tx.green : tx.text;
    final subColor = dark ? Tx.green : tx.muted;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(9.9, 0, 9.9, 10),
        child: Material(
          key: Key('session_${s.id}'),
          color: dark ? Tx.darkGrey1 : tx.card,
          borderRadius: BorderRadius.circular(Tx.radiusCard - 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => unawaited(_open(context)),
            child: SizedBox(
              height: terminal ? 218.3 : 53.7,
              child: Column(
                children: [
                  if (terminal)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(19.8, 17, 19.8, 0),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: RepaintBoundary(
                            child: ValueListenableBuilder<String>(
                              valueListenable: _text,
                              builder: (_, text, _) => Text(
                                text,
                                maxLines: 9,
                                overflow: TextOverflow.clip,
                                style: _previewStyle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  SizedBox(
                    height: terminal ? 48 : 53.7,
                    child: Row(
                      children: [
                        const SizedBox(width: 9.9),
                        OsTile(
                          osId: s.host.osId,
                          size: 33.6,
                          fallbackColor: terminal
                              ? Tx.darkGrey3
                              : Tx.red,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: titleColor,
                                ),
                              ),
                              Row(
                                children: [
                                  sessionKindGlyph(
                                    s.kind,
                                    dropped ? theme.colorScheme.error : subColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      '${terminal ? 'ssh' : 'SFTP'}$extra',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: dropped
                                            ? theme.colorScheme.error
                                            : subColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (dropped)
                          IconButton(
                            key: Key('reconnect_${s.id}'),
                            tooltip: 'Reconnect',
                            color: subColor,
                            icon: const Icon(Icons.refresh_rounded),
                            onPressed: () => unawaited(
                              connectSession(
                                context,
                                s.host,
                                s.kind,
                                existing: s,
                              ),
                            ),
                          ),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: InkWell(
                              key: Key('close_${s.id}'),
                              borderRadius: BorderRadius.circular(8),
                              onTap: () =>
                                  unawaited(SessionManager.instance.close(s)),
                              child: Tooltip(
                                message: 'Close',
                                child: TxCard(
                                  fill: TxFill.variant,
                                  radius: Tx.radiusSmall,
                                  width: 26,
                                  height: 26,
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: tx.muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                      ],
                    ),
                  ),
                  if (terminal) const SizedBox(height: 2.6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

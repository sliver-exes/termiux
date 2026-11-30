import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/common/host_os_avatar.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_entry.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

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
        if (sessions.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.power_off_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No open connections',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Open a host from the Vault to start a terminal or SFTP session.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          itemCount: sessions.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (ctx, i) => _SessionTile(session: sessions[i]),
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
    return Container(
      key: const Key('quickConnectBar'),
      height: 44,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      padding: const EdgeInsets.only(left: 1, right: 9),
      decoration: BoxDecoration(
        color: const Color(0xffe6ebed),
        borderRadius: BorderRadius.circular(22),
      ),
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

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});
  final AppSession session;

  Future<void> _open(BuildContext context) async {
    if (session.isTerminal) {
      await showTerminalTabs(context, session);
    } else if (session.sftp != null) {
      await showSftpSession(context, session);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = session;
    final dropped = s.status == SessionStatus.dropped;
    final status = switch (s.status) {
      SessionStatus.connected => 'Connected',
      SessionStatus.connecting => 'Connecting',
      SessionStatus.dropped => 'Dropped',
      SessionStatus.closed => 'Closed',
    };
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => ListTile(
        key: Key('session_${s.id}'),
        leading: HostOsAvatar(name: s.title, osId: s.host.osId),
        title: Text(s.title),
        subtitle: Text(
          '${s.isTerminal ? 'Terminal' : 'SFTP'}  ·  '
          '${s.host.username.isEmpty ? '' : '${s.host.username}@'}${s.host.address}'
          '  ·  $status',
          style: TextStyle(color: dropped ? scheme.error : null),
        ),
        onTap: () => unawaited(_open(context)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dropped)
              IconButton(
                key: Key('reconnect_${s.id}'),
                tooltip: 'Reconnect',
                icon: const Icon(Icons.refresh),
                onPressed: () => unawaited(
                  connectSession(context, s.host, s.kind, existing: s),
                ),
              ),
            IconButton(
              key: Key('close_${s.id}'),
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: () => unawaited(SessionManager.instance.close(s)),
            ),
          ],
        ),
      ),
    );
  }
}

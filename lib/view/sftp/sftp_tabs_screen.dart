import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/session/session_kind_icon.dart';
import 'package:termiux/view/session/session_screens.dart';
import 'package:termiux/view/session/session_top_bar.dart';
import 'package:termiux/view/sftp/dual_sftp_screen.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';
import 'package:termiux/view/sftp/sftp_send.dart';
import 'package:termiux/view/terminal/host_picker_sheet.dart';
import 'package:termiux/view/transfer/transfers.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';

/// Opens the tabbed SFTP screen on [session]. When it is already open, just
/// selects the tab; an open terminal screen is swapped for it.
Future<void> showSftpTabs(BuildContext context, AppSession session) =>
    showSession(context, session);

/// SFTP screen with the same tab strip as the terminal: one tab per SFTP
/// session, "+" for a new host, and multi-select with "Transfer to..." that
/// sends the files into another tab's current folder.
class SftpTabsScreen extends StatefulWidget {
  const SftpTabsScreen({super.key, this.controller});

  final TransfersController? controller;

  @override
  State<SftpTabsScreen> createState() => _SftpTabsScreenState();
}

class _SftpTabsScreenState extends State<SftpTabsScreen>
    with SessionScreenRegistration {
  @override
  SessionKind get screenKind => SessionKind.sftp;

  final _manager = SessionManager.instance;

  AppSession? get _current {
    final list = _manager.sftps;
    if (list.isEmpty) return null;
    return list.firstWhere(
      (s) => s.id == _manager.selectedSftpId,
      orElse: () => list.last,
    );
  }

  Future<void> _closeTab(AppSession s) async {
    await _manager.close(s);
    if (!mounted || _manager.sftps.isNotEmpty) return;
    final other = _manager.terminals;
    if (other.isNotEmpty) {
      unawaited(showSession(context, other.last));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _newTab() async {
    final hosts = Services.instance.hosts.list();
    final picked = await showBSheet<Host>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => HostPickerSheet(hosts: hosts, kind: SessionKind.sftp),
    );
    if (picked == null || !mounted) return;
    final s = await connectSession(context, picked, SessionKind.sftp);
    if (s != null) _manager.selectSftp(s);
  }

  /// "Transfer to...": lists the other open SFTP tabs as host:path.
  Future<void> _transferTo(AppSession from, List<SftpEntry> selected) async {
    final others = [
      for (final s in _manager.sftps)
        if (s != from && s.isLive && s.sftp != null) s,
    ];
    final target = await showBSheet<AppSession>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: others.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No other SFTP tab is open. Tap + to open one on the '
                  'destination host.',
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ListTile(title: Text('Send to')),
                    for (final s in others)
                      BRow(
                        key: Key('sendTo_${s.id}'),
                        leading: Icon(sessionKindIcon(s.kind)),
                        title: '${s.title}:${s.sftpPath}',
                        mono: true,
                        onTap: () => Navigator.pop(ctx, s),
                      ),
                  ],
                ),
              ),
      ),
    );
    if (target == null || !mounted) return;
    await sendSftpSelection(
      context,
      from: from,
      to: target,
      entries: selected,
      controller: widget.controller,
    );
  }

  @override
  Widget build(BuildContext context) {
    // The Scaffold is built once; only the body follows the session list.
    return Scaffold(
      body: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final sessions = _manager.sftps;
          final current = _current;
          if (current == null) {
            return const BEmptyState(
              icon: Icons.folder_rounded,
              title: 'No open SFTP tabs',
              text: 'Open a host from the Vault to browse its files.',
            );
          }
          final b = context.b;
          return SafeArea(
            // The SFTP screen places its toolbar under the status bar itself.
            top: false,
            child: Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: b.surf,
                    border: Border(bottom: BorderSide(color: b.line)),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: SessionTopBar(
                      sessions: _manager.sessions,
                      selected: current,
                      onSelect: (s) => unawaited(showSession(context, s)),
                      onClose: _closeTab,
                      onAdd: () => unawaited(_newTab()),
                    ),
                  ),
                ),
                Expanded(
                  // The bar already covers the status bar inset.
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: IndexedStack(
                      index: sessions.indexOf(current),
                      children: [
                        for (final s in sessions) _tabBody(s, s == current),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tabBody(AppSession s, bool active) {
    final client = s.sftp;
    if (client == null || s.status == SessionStatus.dropped) {
      return Center(
        key: ValueKey('${s.id}-none'),
        child: TextButton(
          onPressed: () => unawaited(
            connectSession(context, s.host, SessionKind.sftp, existing: s),
          ),
          child: const Text('Reconnect'),
        ),
      );
    }
    return SftpScreen(
      key: ValueKey('${s.id}-${identityHashCode(client)}'),
      title: s.title,
      client: client,
      active: active,
      initialPath: s.sftpPath == '/' ? null : s.sftpPath,
      onPathChanged: (p) => s.sftpPath = p,
      onTransfer: (sel, _) => _transferTo(s, sel),
      extraActions: [
        SftpMenuAction(
          key: const Key('openDualPane'),
          label: 'Dual-pane SFTP',
          onTap: () => unawaited(openDualSftp(context)),
        ),
        SftpMenuAction(
          key: const Key('openTransfersList'),
          label: 'Transfers',
          onTap: () => unawaited(openTransfers(context)),
        ),
      ],
    );
  }
}

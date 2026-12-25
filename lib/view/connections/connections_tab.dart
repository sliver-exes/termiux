import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/core/quick_connect.dart';
import 'package:termiux/core/ui/os_icons.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/transitions.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_input.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_status_dot.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/session/session_kind_icon.dart';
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
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.s12,
              AppSpace.screen,
              0,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Connections',
                style: Theme.of(context).textTheme.headlineMedium,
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
          duration: motionDuration(context),
          child: sessions.isEmpty
              ? const BEmptyState(
                  key: ValueKey('empty'),
                  icon: Icons.power_off_rounded,
                  title: 'No open connections',
                  text:
                      'Open a host from the Vault to start a terminal or SFTP session.',
                )
              : ListView.builder(
                  key: const ValueKey('list'),
                  padding: const EdgeInsets.only(top: AppSpace.s8, bottom: AppSpace.s18),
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
  final _focus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _connect() {
    final t = parseQuickConnect(_text.text);
    if (t == null) {
      setState(
        () => _error = _text.text.trim().isEmpty
            ? 'Type a host to connect to'
            : 'Use user@host or ssh user@host -p port',
      );
      return;
    }
    setState(() => _error = null);
    _focus.unfocus();
    _text.clear();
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
    final b = context.b;
    return Padding(
      key: const Key('quickConnectBar'),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.s12,
        AppSpace.screen,
        AppSpace.s8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BInput(
            controller: _text,
            focusNode: _focus,
            textInputAction: TextInputAction.go,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _connect(),
            hintText: 'Search or "ssh user@hostname -p port"',
            mono: true,
            suffix: TextButton(
              onPressed: _connect,
              child: const Text('Connect'),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s4),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  key: const Key('quickConnectError'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: b.p.bad),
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
  fontFamily: AppFont.mono,
  fontSize: 12,
  height: 1.4,
);

const _previewLines = 9;

/// Preview box height: 156 at 1x text scale (unchanged), growing with the
/// text scale so the same line count still fits.
double _previewHeight(BuildContext context) {
  final extra =
      MediaQuery.textScalerOf(context).scale(_previewStyle.fontSize!) -
      _previewStyle.fontSize!;
  return 156 + _previewLines * _previewStyle.height! * extra;
}

class _SessionTileState extends State<_SessionTile> {
  AppSession get session => widget.session;
  Timer? _throttle;
  bool _dirty = false;
  final _text = ValueNotifier<String>('');

  @override
  void initState() {
    super.initState();
    _text.value = _snapshot();
    if (session.isTerminal) {
      session.watchPreview();
      session.previewChanges.addListener(_onOutput);
    }
  }

  @override
  void dispose() {
    if (session.isTerminal) {
      session.previewChanges.removeListener(_onOutput);
      session.unwatchPreview();
    }
    _throttle?.cancel();
    _text.dispose();
    super.dispose();
  }

  // Output arrives in bursts: refresh the text at most once per
  // session.previewInterval.
  void _onOutput() {
    if (_throttle?.isActive ?? false) {
      _dirty = true;
      return;
    }
    _refresh();
    _throttle = Timer(session.previewInterval, () {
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

  /// The last non-empty lines of the screen, from the session's own output:
  /// no platform view, works while the pane is not mounted.
  String _snapshot() => session.previewText();

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final s = session;
    final terminal = s.isTerminal;
    final dropped = s.status == SessionStatus.dropped;
    final (String word, Color dot) = switch (s.status) {
      SessionStatus.connected => ('', b.p.ok),
      SessionStatus.connecting => ('Connecting', b.p.warn),
      SessionStatus.dropped => ('Dropped', b.p.bad),
      SessionStatus.closed => ('Closed', b.fg3),
    };
    final extra = word.isEmpty ? '' : '  ·  $word';
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BRow(
            key: Key('session_${s.id}'),
            title: s.title,
            subtitle: '${terminal ? 'ssh' : 'SFTP'}$extra',
            leading: OsTile(
              osId: s.host.osId,
              size: AppSize.rowIcon,
              fallbackColor: b.surf2,
            ),
            onTap: () => unawaited(_open(context)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: switch (s.status) {
                    SessionStatus.connected => 'Connected',
                    SessionStatus.connecting => 'Connecting',
                    SessionStatus.dropped => 'Dropped',
                    SessionStatus.closed => 'Closed',
                  },
                  child: BStatusDot(
                    dot,
                    glow: s.status == SessionStatus.connected,
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                sessionKindGlyph(s.kind, dropped ? b.p.bad : b.fg2),
                if (dropped)
                  IconButton(
                    key: Key('reconnect_${s.id}'),
                    tooltip: 'Reconnect',
                    color: b.fg2,
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => unawaited(
                      connectSession(context, s.host, s.kind, existing: s),
                    ),
                  ),
                IconButton(
                  key: Key('close_${s.id}'),
                  tooltip: 'Close',
                  color: b.fg2,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () =>
                      unawaited(SessionManager.instance.close(s)),
                ),
              ],
            ),
          ),
          if (terminal)
            InkWell(
              onTap: () => unawaited(_open(context)),
              splashFactory: NoSplash.splashFactory,
              highlightColor: b.surf2,
              child: ColoredBox(
                color: b.surf,
                child: SizedBox(
                  height: _previewHeight(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.screen,
                      AppSpace.s12,
                      AppSpace.screen,
                      AppSpace.s12,
                    ),
                    child: ExcludeSemantics(
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: RepaintBoundary(
                          child: ValueListenableBuilder<String>(
                            valueListenable: _text,
                            builder: (_, text, _) => Text(
                              text,
                              maxLines: _previewLines,
                              overflow: TextOverflow.clip,
                              style: _previewStyle.copyWith(color: b.fg2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

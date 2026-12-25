import 'package:flutter/widgets.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/connection_probe.dart';
import 'package:termiux/session/network_watcher.dart';
import 'package:termiux/session/reconnect_controller.dart';
import 'package:termiux/session/session_service.dart';
import 'package:termiux/ssh/ssh_connector.dart';

/// The list of open sessions (terminal and SFTP). A plain
/// [ChangeNotifier]; the Connections tab and the terminal tab strip observe
/// it. Keeps the Android foreground service in step with the session count.
class SessionManager extends ChangeNotifier with WidgetsBindingObserver {
  SessionManager({SessionServiceBridge? service})
    : _service = service ?? SessionServiceBridge() {
    _service.onAction = _onNotificationAction;
    _service.listen();
  }

  /// Bumped when the session notification asks to show Connections.
  final ValueNotifier<int> openConnectionsRequests = ValueNotifier(0);

  void _onNotificationAction(String action) {
    if (action == 'disconnectAll') {
      closeAll();
    } else if (action == 'openConnections') {
      openConnectionsRequests.value++;
    }
  }

  static SessionManager _instance = SessionManager();
  static SessionManager get instance => _instance;

  /// Replaces the global manager (widget tests).
  static void forTest(SessionManager manager) => _instance = manager;

  /// Builds the connector that silently reconnects a dropped terminal of
  /// [Host]. Null (tests) disables auto-reconnect.
  ReconnectConnector Function(AppSession session)? reconnectFactory;

  /// Timer source of the reconnect controllers (tests inject a fake).
  ReconnectTimerFactory? reconnectTimers;

  final Map<String, ReconnectController> _reconnectors = {};

  /// Retries pending reconnects when the app returns to the foreground (the
  /// network may have changed meanwhile).
  void observeLifecycle() => WidgetsBinding.instance.addObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      for (final r in _reconnectors.values) {
        r.nudge();
      }
    }
  }

  /// Starts listening for default-network changes (Android).
  void observeNetwork([NetworkChangeBridge? bridge]) =>
      (bridge ?? NetworkChangeBridge()).listen(networkChanged);

  /// How a live connection is checked after a network change (tests inject).
  Future<bool> Function(SshConnection conn) probe = connectionAlive;

  /// The default network changed. Terminals waiting to reconnect retry now;
  /// each live one is probed, and one that does not answer within the probe
  /// timeout is dropped and handed to the reconnect logic at once.
  Future<void> networkChanged() async {
    for (final s in terminals) {
      if (s.status == SessionStatus.dropped) _reconnectors[s.id]?.nudge();
    }
    await Future.wait([
      for (final s in terminals)
        if (s.status == SessionStatus.connected && s.connection != null)
          _probeAfterChange(s, s.connection!),
    ]);
  }

  Future<void> _probeAfterChange(AppSession s, SshConnection conn) async {
    final alive = await probe(conn);
    if (alive ||
        !identical(s.connection, conn) ||
        s.status != SessionStatus.connected) {
      return;
    }
    s.dropNow();
    _reconnectors[s.id]?.nudge();
  }

  final SessionServiceBridge _service;
  final List<AppSession> _sessions = <AppSession>[];
  int _seq = 0;

  /// Which session screen (terminal or SFTP) is on the navigator, if any.
  /// Both show one tab strip over ALL sessions; tapping a tab of the other
  /// kind swaps the screen while every session stays alive.
  SessionKind? openScreen;

  String? selectedTerminalId;

  String? selectedSftpId;

  void selectSftp(AppSession s) {
    selectedSftpId = s.id;
    notifyListeners();
  }

  void selectTerminal(AppSession s) {
    selectedTerminalId = s.id;
    notifyListeners();
  }

  List<AppSession> get sessions => List.unmodifiable(_sessions);
  List<AppSession> get terminals => [
    for (final s in _sessions)
      if (s.isTerminal) s,
  ];

  List<AppSession> get sftps => [
    for (final s in _sessions)
      if (s.kind == SessionKind.sftp) s,
  ];

  AppSession create(Host host, SessionKind kind) {
    final s = AppSession(id: 's${++_seq}', host: host, kind: kind);
    s.addListener(_changed);
    final factory = reconnectFactory;
    if (kind == SessionKind.terminal && factory != null) {
      _reconnectors[s.id] = ReconnectController(
        session: s,
        connector: factory(s),
        timers: reconnectTimers,
      );
    }
    _sessions.add(s);
    _changed();
    return s;
  }

  /// First live session of [kind] for [host], if any.
  AppSession? find(Host host, SessionKind kind) {
    for (final s in _sessions) {
      if (s.host.id == host.id && s.kind == kind && s.isLive) {
        return s;
      }
    }
    return null;
  }

  Future<void> close(AppSession s) async {
    _reconnectors.remove(s.id)?.dispose();
    // Leave the list first so the UI and the foreground service do not wait
    // on a dead link; the network close is bounded.
    s.removeListener(_changed);
    _sessions.remove(s);
    _changed();
    try {
      await s.close().timeout(const Duration(seconds: 3));
    } on Object {
      // Timed out or already gone.
    }
  }

  Future<void> closeAll() =>
      Future.wait([for (final s in List.of(_sessions)) close(s)]);

  void _changed() {
    final live = _sessions
        .where((s) => s.status != SessionStatus.closed)
        .length;
    _service.update(live);
    notifyListeners();
  }
}

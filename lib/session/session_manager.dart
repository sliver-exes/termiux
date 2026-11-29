import 'package:flutter/foundation.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_service.dart';

/// The list of open sessions (terminal and SFTP). A plain
/// [ChangeNotifier]; the Connections tab and the terminal tab strip observe
/// it. Keeps the Android foreground service in step with the session count.
class SessionManager extends ChangeNotifier {
  SessionManager({SessionServiceBridge? service})
    : _service = service ?? SessionServiceBridge();

  static SessionManager _instance = SessionManager();
  static SessionManager get instance => _instance;

  /// Replaces the global manager (widget tests).
  static void forTest(SessionManager manager) => _instance = manager;

  final SessionServiceBridge _service;
  final List<AppSession> _sessions = <AppSession>[];
  int _seq = 0;

  /// True while the tabbed terminal screen is on the navigator.
  bool terminalScreenOpen = false;

  String? selectedTerminalId;

  void selectTerminal(AppSession s) {
    selectedTerminalId = s.id;
    notifyListeners();
  }

  List<AppSession> get sessions => List.unmodifiable(_sessions);
  List<AppSession> get terminals => [
    for (final s in _sessions)
      if (s.isTerminal) s,
  ];

  AppSession create(Host host, SessionKind kind) {
    final s = AppSession(id: 's${++_seq}', host: host, kind: kind);
    s.addListener(_changed);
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
    await s.close();
    s.removeListener(_changed);
    _sessions.remove(s);
    _changed();
  }

  Future<void> closeAll() async {
    for (final s in List.of(_sessions)) {
      await close(s);
    }
  }

  void _changed() {
    final live = _sessions
        .where((s) => s.status != SessionStatus.closed)
        .length;
    _service.update(live);
    notifyListeners();
  }
}

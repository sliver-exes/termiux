import 'dart:async';
import 'dart:math';

import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/reconnect_policy.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_session.dart';

/// A fresh connection and shell produced by a [ReconnectConnector].
class ReconnectResult {
  const ReconnectResult(this.connection, this.shell);
  final SshConnection connection;
  final TerminalSession shell;
}

/// Opens a new connection and shell for a dropped session without any UI.
/// Implementations must reuse stored credentials and the strict host-key
/// check, never trust a new key, and throw (a [ReconnectNeedsUser], a
/// [SshHostKeyRejected], [SshAuthFailed]...) instead of prompting.
abstract interface class ReconnectConnector {
  Future<ReconnectResult> connect(int cols, int rows);
}

typedef ReconnectTimerFactory = Timer Function(Duration d, void Function() cb);

/// Dim marker written into the terminal after a successful reconnect.
const reconnectedMarker = '\r\n\x1b[2m[reconnected]\x1b[0m\r\n';

/// Silently reconnects one dropped terminal [session] with backoff. Reports
/// through [AppSession.reconnect]; the tab shows a small banner, never a
/// dialog. Created by the session manager for every terminal session.
class ReconnectController {
  ReconnectController({
    required this.session,
    required this.connector,
    this.policy = const BackoffPolicy(),
    Random? random,
    DateTime Function()? now,
    ReconnectTimerFactory? timers,
  }) : _random = random ?? Random(),
       _now = now ?? DateTime.now,
       _timers = timers ?? Timer.new {
    session.addListener(_onSession);
  }

  final AppSession session;
  final ReconnectConnector connector;
  final BackoffPolicy policy;
  final Random _random;
  final DateTime Function() _now;
  final ReconnectTimerFactory _timers;

  Timer? _timer;
  bool _disposed = false;
  int _epoch = 0;
  int _attempt = 0;
  DateTime? _dropStart;
  DateTime? _attemptStart;

  /// An attempt in flight longer than this is assumed to sit on a dead
  /// network and is replaced when the app nudges (network change, resume).
  static const staleAttempt = Duration(seconds: 10);

  /// Stops everything: cancels the timer, ignores an attempt in flight.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    _timer?.cancel();
    _timer = null;
    session.removeListener(_onSession);
  }

  /// App came back to the foreground or the network changed: retry now, start
  /// a fresh round when the last one gave up, or replace an attempt that has
  /// been in flight for over [staleAttempt].
  void nudge() {
    if (_disposed || session.status != SessionStatus.dropped) return;
    switch (session.reconnect.phase) {
      case ReconnectPhase.waiting:
        _timer?.cancel();
        _timer = null;
        unawaited(_attemptNow());
      case ReconnectPhase.gaveUp:
        _begin();
      case ReconnectPhase.connecting:
        final started = _attemptStart;
        if (started != null && _now().difference(started) > staleAttempt) {
          // _attemptNow bumps the epoch, so the old attempt's result is
          // discarded (a late success is closed by _discard).
          unawaited(_attemptNow());
        }
      case ReconnectPhase.idle:
      case ReconnectPhase.stopped:
        break;
    }
  }

  void _onSession() {
    if (_disposed) return;
    switch (session.status) {
      case SessionStatus.closed:
        dispose();
      case SessionStatus.connected:
      case SessionStatus.connecting:
        // Manual reconnect or success: forget any pending work.
        _epoch++;
        _timer?.cancel();
        _timer = null;
        if (session.reconnect.phase != ReconnectPhase.idle) {
          session.setReconnect(ReconnectState.idle);
        }
      case SessionStatus.dropped:
        if (session.reconnect.phase != ReconnectPhase.idle) return;
        final drop = session.lastDrop;
        if (drop == null || !reasonAllowsReconnect(drop.reason)) return;
        _begin();
    }
  }

  void _begin() {
    _epoch++;
    _timer?.cancel();
    _attempt = 0;
    _dropStart = _now();
    _scheduleNext();
  }

  void _scheduleNext() {
    final elapsed = _now().difference(_dropStart ?? _now());
    if (policy.exhausted(_attempt, elapsed)) {
      session.setReconnect(
        ReconnectState(ReconnectPhase.gaveUp, attempt: _attempt),
      );
      return;
    }
    _attempt++;
    final delay = policy.delay(_attempt, _random);
    session.setReconnect(
      ReconnectState(ReconnectPhase.waiting, attempt: _attempt, delay: delay),
    );
    final epoch = _epoch;
    _timer = _timers(delay, () {
      if (epoch == _epoch) unawaited(_attemptNow());
    });
  }

  Future<void> _attemptNow() async {
    if (_disposed || session.status != SessionStatus.dropped) return;
    _timer = null;
    final epoch = ++_epoch;
    _attemptStart = _now();
    session.setReconnect(
      ReconnectState(ReconnectPhase.connecting, attempt: _attempt),
    );
    ReconnectResult result;
    try {
      final size = session.lastViewSize;
      result = await connector.connect(
        size?.$1 ?? session.terminal.viewWidth,
        size?.$2 ?? session.terminal.viewHeight,
      );
    } on Object catch (e) {
      if (epoch != _epoch || _disposed) return;
      final reason = classifyConnectError(e);
      if (!reasonAllowsReconnect(reason)) {
        if (reason == DisconnectReason.authFailed) session.typedPassword = null;
        session.setReconnect(
          ReconnectState(ReconnectPhase.stopped, attempt: _attempt),
          error: switch (reason) {
            DisconnectReason.hostKey =>
              'Host key not trusted. Not reconnecting automatically.',
            DisconnectReason.authFailed =>
              'Authentication failed. Not reconnecting automatically.',
            _ => 'Needs your input. Not reconnecting automatically.',
          },
        );
        return;
      }
      _scheduleNext();
      return;
    }
    if (epoch != _epoch ||
        _disposed ||
        session.status != SessionStatus.dropped) {
      // Closed or reconnected by hand while we were connecting.
      unawaited(_discard(result));
      return;
    }
    // attach() closes the connection it replaces.
    session.attach(result.connection, shellSession: result.shell);
    session.writeLocal(reconnectedMarker);
    session.setReconnect(ReconnectState.idle);
  }

  Future<void> _discard(ReconnectResult r) async {
    try {
      await r.shell.close();
      await r.connection.close();
    } on Object {
      // Already gone.
    }
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/reconnect_controller.dart';
import 'package:termiux/session/reconnect_policy.dart';
import 'package:termiux/session/services_reconnect_connector.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/session/session_service.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/testing/fakes.dart';

import 'support/ui2_support.dart';

class _FixedRandom implements Random {
  _FixedRandom(this.value);
  final double value;
  @override
  double nextDouble() => value;
  @override
  bool nextBool() => value >= 0.5;
  @override
  int nextInt(int max) => (value * max).floor();
}

class _FakeTimer implements Timer {
  _FakeTimer(this.duration, this.callback);
  final Duration duration;
  final void Function() callback;
  bool cancelled = false;
  bool fired = false;
  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled && !fired;
  @override
  int get tick => fired ? 1 : 0;
  void fire() {
    fired = true;
    callback();
  }
}

class _Timers {
  final List<_FakeTimer> all = [];
  Timer make(Duration d, void Function() cb) {
    final t = _FakeTimer(d, cb);
    all.add(t);
    return t;
  }

  _FakeTimer get last => all.last;
}

class _FakeConnector implements ReconnectConnector {
  final List<Object> script = [];
  Object? fallback;
  final List<(int, int)> calls = [];
  final List<FakeSshConnection> made = [];
  final List<FakeTerminalSession> shells = [];

  @override
  Future<ReconnectResult> connect(int cols, int rows) async {
    calls.add((cols, rows));
    final next = script.isNotEmpty ? script.removeAt(0) : fallback;
    if (next != null) throw next;
    final conn = FakeSshConnection(InMemorySftpClient());
    final shell = FakeTerminalSession()..resizes.add((cols, rows));
    made.add(conn);
    shells.add(shell);
    return ReconnectResult(conn, shell);
  }
}

Future<void> _pump() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _GatedConnector implements ReconnectConnector {
  _GatedConnector(this.gate, this.onCall);
  final Completer<ReconnectResult> gate;
  final void Function() onCall;
  @override
  Future<ReconnectResult> connect(int cols, int rows) {
    onCall();
    return gate.future;
  }
}

class _Rig {
  _Rig({
    BackoffPolicy policy = const BackoffPolicy(),
    DateTime Function()? now,
  }) {
    session = AppSession(
      id: 's1',
      host: const Host(id: 'h', label: 'h', address: 'a'),
      kind: SessionKind.terminal,
    );
    controller = ReconnectController(
      session: session,
      connector: connector,
      policy: policy,
      random: _FixedRandom(0.5),
      now: now,
      timers: timers.make,
    );
  }
  final connector = _FakeConnector();
  final timers = _Timers();
  late final AppSession session;
  late final ReconnectController controller;
  late FakeSshConnection conn;
  late FakeTerminalSession shell;

  Future<void> connect() async {
    conn = FakeSshConnection(InMemorySftpClient());
    shell = FakeTerminalSession();
    session.attach(conn, shellSession: shell);
    await _pump();
  }

  String get screen => session.terminal.buffer.getText();
}

void main() {
  group('BackoffPolicy', () {
    test('schedule doubles from 1s and caps at 30s', () {
      const p = BackoffPolicy();
      expect(
        [for (var i = 1; i <= 8; i++) p.nominalDelay(i).inSeconds],
        [1, 2, 4, 8, 16, 30, 30, 30],
      );
      expect(p.nominalDelay(500), const Duration(seconds: 30));
    });

    test('jitter stays within 20 percent and never above the cap', () {
      const p = BackoffPolicy();
      expect(p.delay(3, _FixedRandom(0)), const Duration(milliseconds: 3200));
      expect(p.delay(3, _FixedRandom(0.5)), const Duration(seconds: 4));
      expect(p.delay(3, _FixedRandom(1)), const Duration(milliseconds: 4800));
      expect(p.delay(9, _FixedRandom(1)), const Duration(seconds: 30));
    });

    test('exhausted by attempts or elapsed time', () {
      const p = BackoffPolicy();
      expect(p.exhausted(9, const Duration(minutes: 1)), isFalse);
      expect(p.exhausted(10, const Duration(seconds: 1)), isTrue);
      expect(p.exhausted(2, const Duration(minutes: 5)), isTrue);
    });
  });

  group('classification', () {
    test('only transport errors are retried', () {
      expect(
        classifyConnectError(const SshAuthFailed()),
        DisconnectReason.authFailed,
      );
      expect(
        classifyConnectError(
          SshHostKeyRejected(
            const HostKeyInfo(
              host: 'a',
              port: 22,
              keyType: 'ssh-ed25519',
              fingerprint: 'x',
            ),
          ),
        ),
        DisconnectReason.hostKey,
      );
      expect(
        classifyConnectError(const SshKeyPassphraseException(wrong: false)),
        DisconnectReason.needsInteraction,
      );
      expect(
        classifyConnectError(const ReconnectNeedsUser('x')),
        DisconnectReason.needsInteraction,
      );
      expect(
        classifyConnectError(const SshException('timed out')),
        DisconnectReason.transport,
      );
      for (final r in DisconnectReason.values) {
        expect(reasonAllowsReconnect(r), r == DisconnectReason.transport);
      }
    });

    test('shell exit with a status is not a transport drop', () async {
      final r = _Rig();
      await r.connect();
      r.shell.exitStatus = 0;
      await r.shell.endRemote(code: 0);
      await _pump();
      expect(r.session.status, SessionStatus.dropped);
      expect(r.session.lastDrop!.reason, DisconnectReason.remoteExit);
      expect(r.session.lastDrop!.exitStatus, 0);
      expect(r.timers.all, isEmpty);
      expect(r.session.reconnect.phase, ReconnectPhase.idle);
    });

    test('connection loss is a transport drop', () async {
      final r = _Rig();
      await r.connect();
      await r.conn.close();
      await _pump();
      expect(r.session.lastDrop!.reason, DisconnectReason.transport);
    });

    test(
      'stream end without status then connection loss is transport',
      () async {
        final r = _Rig();
        await r.connect();
        await r.shell.endRemote();
        await _pump();
        await r.conn.close();
        await _pump();
        expect(r.session.lastDrop!.reason, DisconnectReason.transport);
        expect(r.timers.all, hasLength(1));
      },
    );

    test('user close never reconnects', () async {
      final r = _Rig();
      await r.connect();
      await r.session.close();
      await _pump();
      expect(r.session.status, SessionStatus.closed);
      expect(r.session.lastDrop, isNull);
      expect(r.timers.all, isEmpty);
      expect(r.connector.calls, isEmpty);
    });
  });

  group('ReconnectController', () {
    test(
      'drop -> reconnect keeps scrollback, size and writes the marker',
      () async {
        final r = _Rig();
        await r.connect();
        r.session.terminal.write('hello scrollback\r\n');
        r.session.terminal.resize(100, 30);
        await r.conn.close();
        await _pump();

        expect(r.session.reconnect.phase, ReconnectPhase.waiting);
        expect(r.session.reconnect.attempt, 1);
        expect(r.timers.last.duration, const Duration(seconds: 1));
        r.timers.last.fire();
        await _pump();

        expect(r.connector.calls.single, (100, 30));
        expect(r.session.status, SessionStatus.connected);
        expect(r.session.reconnect.phase, ReconnectPhase.idle);
        expect(r.session.shell, same(r.connector.shells.single));
        expect(r.screen, contains('hello scrollback'));
        expect(r.screen, contains('[reconnected]'));
        expect(r.conn.done, completes); // old connection closed
      },
    );

    test('the marker reaches the raw output and the view size is reused', () async {
      final r = _Rig();
      await r.connect();
      r.session.resizePty(120, 40); // what the native Termux view reports
      await r.conn.close();
      await _pump();
      r.timers.last.fire();
      await _pump();

      expect(r.connector.calls.single, (120, 40));
      final raw = r.session.rawHistory.expand((c) => c).toList();
      expect(utf8.decode(raw), contains('[reconnected]'));
    });

    test('closing the session cancels a pending resize', () async {
      final r = _Rig();
      await r.connect();
      r.session.resizePty(50, 20);
      await r.session.close();
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(r.shell.resizes, isNot(contains((50, 20))));
    });

    test('a second drop after success reconnects again', () async {
      final r = _Rig();
      await r.connect();
      await r.conn.close();
      await _pump();
      r.timers.last.fire();
      await _pump();
      await r.connector.made.single.close();
      await _pump();
      expect(r.session.reconnect.phase, ReconnectPhase.waiting);
      expect(r.session.reconnect.attempt, 1);
      expect(r.timers.all, hasLength(2));
    });

    test(
      'repeated failure backs off, then gives up (tap to reconnect)',
      () async {
        final r = _Rig();
        r.connector.fallback = const SshException('network unreachable');
        await r.connect();
        await r.conn.close();
        await _pump();
        final delays = <int>[];
        while (r.session.reconnect.phase == ReconnectPhase.waiting) {
          delays.add(r.timers.last.duration.inSeconds);
          r.timers.last.fire();
          await _pump();
        }
        expect(r.session.reconnect.phase, ReconnectPhase.gaveUp);
        expect(delays, [1, 2, 4, 8, 16, 30, 30, 30, 30, 30]);
        expect(r.connector.calls, hasLength(10));
        expect(r.session.status, SessionStatus.dropped);
        expect(r.timers.last.isActive, isFalse);
      },
    );

    test('gives up when the time budget is spent', () async {
      var t = DateTime(2026);
      final r = _Rig(now: () => t);
      r.connector.fallback = const SshException('down');
      await r.connect();
      await r.conn.close();
      await _pump();
      t = t.add(const Duration(minutes: 6));
      r.timers.last.fire();
      await _pump();
      expect(r.session.reconnect.phase, ReconnectPhase.gaveUp);
      expect(r.connector.calls, hasLength(1));
    });

    test('host-key mismatch stops auto-reconnect', () async {
      final r = _Rig();
      r.connector.script.add(
        SshHostKeyRejected(
          const HostKeyInfo(
            host: 'a',
            port: 22,
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:evil',
          ),
        ),
      );
      await r.connect();
      await r.conn.close();
      await _pump();
      r.timers.last.fire();
      await _pump();
      expect(r.session.reconnect.phase, ReconnectPhase.stopped);
      expect(r.timers.all, hasLength(1));
      expect(r.session.status, SessionStatus.dropped);
      expect(r.session.lastError, contains('Host key'));
    });

    test('auth failure stops auto-reconnect', () async {
      final r = _Rig();
      r.connector.script.add(const SshAuthFailed());
      await r.connect();
      await r.conn.close();
      await _pump();
      r.timers.last.fire();
      await _pump();
      expect(r.session.reconnect.phase, ReconnectPhase.stopped);
      expect(r.timers.all, hasLength(1));
    });

    test('closing the tab cancels the pending timer', () async {
      final manager = SessionManager(
        service: SessionServiceBridge(enabled: false),
      );
      final connector = _FakeConnector();
      final timers = _Timers();
      manager.reconnectFactory = (_) => connector;
      manager.reconnectTimers = timers.make;
      final s = manager.create(
        const Host(id: 'h', label: 'h', address: 'a'),
        SessionKind.terminal,
      );
      final conn = FakeSshConnection(InMemorySftpClient());
      s.attach(conn, shellSession: FakeTerminalSession());
      await conn.close();
      await _pump();
      expect(timers.all, hasLength(1));
      await manager.close(s);
      expect(timers.last.isActive, isFalse);
      expect(connector.calls, isEmpty);
      expect(s.status, SessionStatus.closed);
    });

    test('controller dispose cancels timer and ignores late results', () async {
      final r = _Rig();
      await r.connect();
      await r.conn.close();
      await _pump();
      final timer = r.timers.last;
      r.controller.dispose();
      expect(timer.cancelled, isTrue);
      await r.session.close();
      expect(r.connector.calls, isEmpty);
    });

    test('closing during an attempt discards the new connection', () async {
      final r = _Rig();
      await r.connect();
      await r.conn.close();
      await _pump();
      r.timers.last.fire();
      await r.session.close();
      await _pump();
      expect(r.session.status, SessionStatus.closed);
      expect(r.session.shell, isNot(same(r.connector.shells.firstOrNull)));
      expect(r.connector.shells.single.closed, isTrue);
    });

    test('nudge replaces an attempt in flight for over 10 s', () async {
      var clock = DateTime(2026);
      final timers = _Timers();
      final session = AppSession(
        id: 's9',
        host: const Host(id: 'h', label: 'h', address: 'a'),
        kind: SessionKind.terminal,
      );
      var calls = 0;
      final ctl = ReconnectController(
        session: session,
        connector: _GatedConnector(Completer<ReconnectResult>(), () => calls++),
        random: _FixedRandom(0.5),
        now: () => clock,
        timers: timers.make,
      );
      session.attach(
        FakeSshConnection(InMemorySftpClient()),
        shellSession: FakeTerminalSession(),
      );
      await _pump();
      session.dropNow();
      timers.last.fire();
      await _pump();
      expect(calls, 1);
      ctl.nudge();
      expect(calls, 1, reason: 'too young to replace');
      clock = clock.add(const Duration(seconds: 11));
      ctl.nudge();
      expect(calls, 2);
      ctl.dispose();
    });

    test('nudge on resume retries now, or restarts after giving up', () async {
      final r = _Rig();
      r.connector.fallback = const SshException('down');
      await r.connect();
      await r.conn.close();
      await _pump();
      r.controller.nudge();
      await _pump();
      expect(r.connector.calls, hasLength(1));
      expect(r.timers.all.first.cancelled, isTrue);
      while (r.session.reconnect.phase == ReconnectPhase.waiting) {
        r.timers.last.fire();
        await _pump();
      }
      expect(r.session.reconnect.phase, ReconnectPhase.gaveUp);
      r.connector.fallback = null;
      r.controller.nudge();
      expect(r.session.reconnect.phase, ReconnectPhase.waiting);
      r.timers.last.fire();
      await _pump();
      expect(r.session.status, SessionStatus.connected);
    });
  });

  group('ServicesReconnectConnector', () {
    const host = Host(
      id: 'h1',
      label: 'alpha',
      address: '10.0.0.1',
      username: 'root',
    );

    Future<AppSession> sessionFor(Host h, {String? typed}) async {
      final s = AppSession(id: 's', host: h, kind: SessionKind.terminal)
        ..typedPassword = typed;
      return s;
    }

    testWidgets('reconnects with a known key and typed password', (
      tester,
    ) async {
      final env = await buildEnv(
        tester,
        known: const [
          KnownHost(
            hostPort: '10.0.0.1:22',
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:abc123',
          ),
        ],
      );
      final c = ServicesReconnectConnector(
        await sessionFor(host, typed: 'secret'),
        env.services,
      );
      final r = await tester.runAsync(() => c.connect(90, 28));
      expect(r!.shell, isNotNull);
      expect(env.ssh.connections, hasLength(1));
    });

    testWidgets('a changed host key is rejected and never trusted', (
      tester,
    ) async {
      final env = await buildEnv(
        tester,
        ssh: Ui2Connector(fingerprint: 'SHA256:attacker'),
        known: const [
          KnownHost(
            hostPort: '10.0.0.1:22',
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:abc123',
          ),
        ],
      );
      final c = ServicesReconnectConnector(
        await sessionFor(host, typed: 'secret'),
        env.services,
      );
      await tester.runAsync(() async {
        await expectLater(
          c.connect(80, 24),
          throwsA(isA<SshHostKeyRejected>()),
        );
      });
      final kept = env.services.knownHosts.list();
      expect(kept.single.fingerprint, 'SHA256:abc123');
    });

    testWidgets('an unknown host is not auto-trusted', (tester) async {
      final env = await buildEnv(tester);
      final c = ServicesReconnectConnector(
        await sessionFor(host, typed: 'secret'),
        env.services,
      );
      await tester.runAsync(() async {
        await expectLater(
          c.connect(80, 24),
          throwsA(isA<SshHostKeyRejected>()),
        );
      });
      expect(env.services.knownHosts.list(), isEmpty);
    });

    testWidgets('no stored credentials needs the user', (tester) async {
      final env = await buildEnv(tester);
      final c = ServicesReconnectConnector(
        await sessionFor(host),
        env.services,
      );
      await tester.runAsync(() async {
        await expectLater(
          c.connect(80, 24),
          throwsA(isA<ReconnectNeedsUser>()),
        );
      });
      expect(env.ssh.attempts, 0);
    });

    testWidgets('keyboard-interactive questions need the user', (tester) async {
      final env = await buildEnv(
        tester,
        ssh: Ui2Connector(
          kbdRounds: const [
            [KbdQuestion('Verification code: ')],
          ],
          kbdExpected: const ['123456'],
        ),
        known: const [
          KnownHost(
            hostPort: '10.0.0.1:22',
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:abc123',
          ),
        ],
      );
      final c = ServicesReconnectConnector(
        await sessionFor(host, typed: 'secret'),
        env.services,
      );
      await tester.runAsync(() async {
        await expectLater(
          c.connect(80, 24),
          throwsA(isA<ReconnectNeedsUser>()),
        );
      });
    });
  });
}

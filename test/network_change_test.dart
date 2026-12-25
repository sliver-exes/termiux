import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/connection_probe.dart';
import 'package:termiux/session/reconnect_controller.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/session/session_service.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/testing/fakes.dart';

class _Timer implements Timer {
  _Timer(this.callback);
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled;
  @override
  int get tick => 0;
}

class _Connector implements ReconnectConnector {
  int calls = 0;
  @override
  Future<ReconnectResult> connect(int cols, int rows) async {
    calls++;
    return ReconnectResult(
      FakeSshConnection(InMemorySftpClient()),
      FakeTerminalSession(),
    );
  }
}

/// A connection whose commands never answer, or answer with [error].
class _Silent extends FakeSshConnection implements SshRemoteOps {
  _Silent({this.error}) : super(InMemorySftpClient());
  final Object? error;

  @override
  Future<ExecOutput> exec(
    String command, {
    Duration timeout = const Duration(seconds: 60),
    Uint8List? stdin,
  }) {
    final e = error;
    if (e != null) return Future<ExecOutput>.error(e);
    return Completer<ExecOutput>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingService extends SessionServiceBridge {
  _CountingService() : super(enabled: false);
  final counts = <int>[];
  @override
  void update(int liveSessions) => counts.add(liveSessions);
}

Future<void> _pump() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  const host = Host(id: 'h', label: 'h', address: 'a');

  late SessionManager manager;
  late _Connector connector;

  setUp(() {
    manager = SessionManager(service: SessionServiceBridge(enabled: false));
    connector = _Connector();
    manager.reconnectFactory = (_) => connector;
    manager.reconnectTimers = (d, cb) => _Timer(cb);
  });

  test('a live session that does not answer is dropped and reconnects at once', () async {
    final s = manager.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    manager.probe = (_) async => false;
    await manager.networkChanged();
    await _pump();
    expect(connector.calls, 1);
    expect(s.status, SessionStatus.connected);
    expect(s.lastDrop, isNull);
  });

  test('a session that answers the probe is left alone', () async {
    final s = manager.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    manager.probe = (_) async => true;
    await manager.networkChanged();
    await _pump();
    expect(connector.calls, 0);
    expect(s.status, SessionStatus.connected);
  });

  test('a session replaced while the probe ran is not dropped', () async {
    final s = manager.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    final gate = Completer<bool>();
    manager.probe = (_) => gate.future;
    final done = manager.networkChanged();
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    gate.complete(false);
    await done;
    await _pump();
    expect(connector.calls, 0);
    expect(s.status, SessionStatus.connected);
  });

  test('a connected SFTP session is probed and dropped when silent', () async {
    final s = manager.create(host, SessionKind.sftp);
    s.attach(FakeSshConnection(InMemorySftpClient()), sftpClient: InMemorySftpClient());
    manager.probe = (_) async => false;
    await manager.networkChanged();
    expect(s.status, SessionStatus.dropped);
  });

  test('probes of one session do not stack', () async {
    final s = manager.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    var calls = 0;
    final gate = Completer<bool>();
    manager.probe = (_) {
      calls++;
      return gate.future;
    };
    final a = manager.networkChanged();
    final b = manager.networkChanged();
    gate.complete(true);
    await Future.wait([a, b]);
    expect(calls, 1);
  });

  test('closing a session clears selection, history and password', () async {
    final s = manager.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    s.typedPassword = 'pw';
    s.writeLocal('x');
    manager.selectTerminal(s);
    await manager.close(s);
    await _pump();
    expect(manager.selectedTerminalId, isNull);
    expect(s.typedPassword, isNull);
    expect(s.rawHistory, isEmpty);
    expect(() => s.addListener(() {}), throwsFlutterError);
  });

  test('a dropped session counts as live only while it reconnects', () async {
    final svc = _CountingService();
    final m = SessionManager(service: svc);
    m.reconnectFactory = (_) => connector;
    m.reconnectTimers = (d, cb) => _Timer(cb);
    final s = m.create(host, SessionKind.terminal);
    s.attach(FakeSshConnection(InMemorySftpClient()), shellSession: FakeTerminalSession());
    expect(svc.counts.last, 1);
    s.dropNow();
    s.setReconnect(const ReconnectState(ReconnectPhase.gaveUp));
    expect(svc.counts.last, 0);
  });

  group('connectionAlive', () {
    test('silence is dead', () async {
      expect(
        await connectionAlive(_Silent(), timeout: const Duration(milliseconds: 20)),
        isFalse,
      );
    });

    test('an error answer still proves the link works', () async {
      expect(
        await connectionAlive(
          _Silent(error: const SshException('exec refused')),
          timeout: const Duration(milliseconds: 20),
        ),
        isTrue,
      );
    });

    test('a connection that cannot run commands is assumed alive', () async {
      expect(await connectionAlive(FakeSshConnection(InMemorySftpClient())), isTrue);
    });
  });
}

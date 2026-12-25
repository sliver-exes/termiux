import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/connect/connect_controller.dart';

import 'support/ui2_support.dart';

/// Connector that waits for [gate] before it connects.
class _GatedConnector extends Ui2Connector {
  // Created on first use, inside runAsync: a Completer built in the fake-async
  // zone of the test body would not wake a waiter running in the real zone.
  late final gate = Completer<void>();

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
    KeyboardInteractiveHandler? keyboardInteractive,
  }) async {
    await gate.future;
    return super.connect(
      target,
      credentials,
      verifyHostKey: verifyHostKey,
      keyboardInteractive: keyboardInteractive,
    );
  }
}

const _known = KnownHost(
  hostPort: '10.0.0.1:22',
  keyType: 'ssh-ed25519',
  fingerprint: 'SHA256:abc123',
);

Host _quick() => const Host(
  label: '10.0.0.1',
  address: '10.0.0.1',
  username: 'root',
  auth: AuthRef.password('secret'),
);

void main() {
  testWidgets('quick connect to an unsaved host leaves no Host record', (
    tester,
  ) async {
    final env = await buildEnv(tester, known: [_known]);
    final c = ConnectController(
      host: _quick(),
      kind: SessionKind.terminal,
      services: env.services,
      manager: SessionManager.instance,
    );
    final session = await tester.runAsync(() async {
      final s = await c.start();
      // Let the best-effort OS detection finish.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return s;
    });
    expect(session, isNotNull);
    expect(env.services.hosts.list(), isEmpty);
    c.dispose();
  });

  testWidgets('a connect that finishes after cancel is closed, no session', (
    tester,
  ) async {
    final ssh = _GatedConnector();
    final env = await buildEnv(tester, ssh: ssh, known: [_known]);
    final c = ConnectController(
      host: _quick(),
      kind: SessionKind.terminal,
      services: env.services,
      manager: SessionManager.instance,
    );
    final session = await tester.runAsync(() async {
      final run = c.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      c.cancel();
      c.dispose();
      ssh.gate.complete();
      return run;
    });
    expect(session, isNull);
    expect(SessionManager.instance.terminals, isEmpty);
    expect(ssh.connections.single.closed, isTrue);
  });
}

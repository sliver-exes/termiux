import 'dart:async';

import 'package:termiux/app/services.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/reconnect_controller.dart';
import 'package:termiux/session/reconnect_policy.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/connect/connect_controller.dart' show resolveJumps;

/// Non-interactive reconnect for [session]: stored credentials (plus a
/// password typed at the first connect), the same [TofuHostKeyVerifier]
/// against the known-hosts store, no dialogs. The verifier's callback only
/// ever answers false, so an unknown or changed key is rejected and never
/// saved. A passphrase prompt or a keyboard-interactive question stops the
/// attempt with [ReconnectNeedsUser].
class ServicesReconnectConnector implements ReconnectConnector {
  ServicesReconnectConnector(this.session, this.services);

  final AppSession session;
  final Services services;

  /// Upper bound of one attempt; an attempt on a dead network would hang.
  static const connectTimeout = Duration(seconds: 20);

  @override
  Future<ReconnectResult> connect(int cols, int rows) async {
    final host = session.host;
    final creds = services.credentials.resolve(
      host,
      passwordOverride: session.typedPassword,
    );
    if (creds.password == null && creds.privateKeyPem == null) {
      throw const ReconnectNeedsUser('No stored credentials');
    }
    final verifier = TofuHostKeyVerifier(
      services.knownHosts,
      // Known matching key: accepted before this is reached. Anything else
      // (new host, changed key) is refused; never auto-trust.
      (info, previous) => false,
    );
    // A removed or looping jump host will not fix itself, so do not retry.
    final List<SshJump> jumps;
    try {
      jumps = resolveJumps(services, host);
    } on SshException catch (e) {
      throw ReconnectNeedsUser(e.message);
    }
    var interaction = false;
    final SshConnection conn;
    try {
      final pending = services.ssh.connect(
        SshTarget(
          host: host.address,
          port: host.port,
          keepAlive: host.keepAlive,
          jumps: jumps,
        ),
        creds,
        verifyHostKey: verifier.call,
        keyboardInteractive: (name, instructions, questions) {
          interaction = true;
          return null;
        },
      );
      conn = await pending.timeout(
        connectTimeout,
        onTimeout: () {
          // A connection that completes later is closed, not leaked.
          unawaited(
            pending.then<void>((c) => c.close(), onError: (Object _) {}),
          );
          throw const SshException('Connection attempt timed out');
        },
      );
    } on SshException catch (e) {
      if (interaction && e is! SshHostKeyRejected) {
        throw const ReconnectNeedsUser('Needs keyboard-interactive input');
      }
      rethrow;
    }
    try {
      final shell = await conn.openShell(cols: cols, rows: rows);
      return ReconnectResult(conn, shell);
    } on Object {
      await conn.close();
      rethrow;
    }
  }
}

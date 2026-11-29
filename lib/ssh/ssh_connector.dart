import 'dart:async';

import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/terminal/terminal_session.dart';

/// A host key presented by a server, for the verification hook.
class HostKeyInfo {
  const HostKeyInfo({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
  });
  final String host;
  final int port;

  /// For example `ssh-ed25519`.
  final String keyType;

  /// OpenSSH style, `SHA256:<base64>`.
  final String fingerprint;

  String get hostPort => '$host:$port';
}

/// Return true to continue connecting, false to abort. Called on every
/// connect, so it is the place for trust-on-first-use logic.
typedef HostKeyVerifier = FutureOr<bool> Function(HostKeyInfo info);

/// What to log in with. Give a password, a key, or both (key is tried first).
class SshCredentials {
  const SshCredentials({
    required this.username,
    this.password,
    this.privateKeyPem,
    this.passphrase,
  });
  final String username;
  final String? password;
  final String? privateKeyPem;
  final String? passphrase;
}

class SshTarget {
  const SshTarget({
    required this.host,
    this.port = 22,
    this.keepAlive = const Duration(seconds: 30),
    this.timeout = const Duration(seconds: 15),
    this.jumps = const <SshJump>[],
  });
  final String host;
  final int port;

  /// Jump hosts, connected in order; the last one tunnels to [host].
  final List<SshJump> jumps;

  /// [Duration.zero] disables keep-alive.
  final Duration keepAlive;
  final Duration timeout;
}

/// One jump host hop for [SshTarget.jumps].
class SshJump {
  const SshJump(this.target, this.credentials);
  final SshTarget target;
  final SshCredentials credentials;
}

class SshException implements Exception {
  const SshException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SshAuthFailed extends SshException {
  const SshAuthFailed() : super('Authentication failed');
}

class SshHostKeyRejected extends SshException {
  SshHostKeyRejected(this.info)
    : super('Host key rejected for ${info.hostPort}');
  final HostKeyInfo info;
}

/// The private key needs a passphrase, or the one given is wrong.
class SshKeyPassphraseException extends SshException {
  const SshKeyPassphraseException({required this.wrong})
    : super(wrong ? 'Wrong key passphrase' : 'The key needs a passphrase');
  final bool wrong;
}

/// SSH is not linked in this build.
class SshUnavailable extends SshException {
  const SshUnavailable()
    : super('The SSH core is not part of this build yet.');
}

/// An authenticated SSH connection.
abstract interface class SshConnection {
  /// Interactive shell with a pty of [cols] x [rows].
  Future<TerminalSession> openShell({int cols = 80, int rows = 24});

  /// SFTP subsystem on this connection.
  Future<SftpClient> openSftp();

  Future<void> get done;
  Future<void> close();
}

/// Opens SSH connections. There is deliberately no SSH implementation in
/// Dart: the real one is the Rust core (russh via flutter_rust_bridge, under
/// `rust/`), which implements this interface. Tests use `FakeSshConnector`.
abstract interface class SshConnector {
  /// Connects, verifies the host key through [verifyHostKey] (rejects when it
  /// returns false; accepts everything when null) and authenticates.
  /// Throws [SshHostKeyRejected], [SshAuthFailed] or another [SshException].
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
  });
}

/// Placeholder wired into the app until the Rust core lands.
class UnavailableSshConnector implements SshConnector {
  const UnavailableSshConnector();

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
  }) => Future<SshConnection>.error(const SshUnavailable());
}

/// Trust on first use: unknown hosts go to the callback; a known host whose
/// fingerprint changed also goes there (with the previous record) and is
/// trusted again only if the user agrees. Accepted keys are saved.
/// Pass an instance's `call` as the connector's `verifyHostKey`.
class TofuHostKeyVerifier {
  TofuHostKeyVerifier(this._known, this._ask);

  final RecordRepository<KnownHost> _known;
  final FutureOr<bool> Function(HostKeyInfo info, KnownHost? previous) _ask;

  Future<bool> call(HostKeyInfo info) async {
    KnownHost? previous;
    for (final k in _known.list()) {
      if (k.hostPort == info.hostPort && k.keyType == info.keyType) {
        previous = k;
        break;
      }
    }
    if (previous != null && previous.fingerprint == info.fingerprint) {
      return true;
    }
    if (!await _ask(info, previous)) {
      return false;
    }
    await _known.save(
      KnownHost(
        id: previous?.id ?? '',
        hostPort: info.hostPort,
        keyType: info.keyType,
        fingerprint: info.fingerprint,
      ),
    );
    return true;
  }
}

import 'dart:typed_data';

import 'package:termiux/ssh/ssh_connector.dart';

/// Captured result of a remote command.
class ExecOutput {
  const ExecOutput(this.stdout, this.stderr, this.exitCode);
  final String stdout;
  final String stderr;
  final int? exitCode;
}

/// Detected remote OS. [osId] is a Simple Icons slug (ubuntu, debian, fedora,
/// centos, redhat, rockylinux, almalinux, archlinux, alpinelinux, opensuse,
/// nixos, gentoo, kalilinux, linuxmint, manjaro, raspberrypi, proxmox,
/// openwrt, freebsd, openbsd, apple, windows, synology, android, linux).
class RemoteOs {
  const RemoteOs(this.osId, this.prettyName, this.arch);
  final String osId;
  final String prettyName;
  final String arch;
}

/// A running port forward.
abstract interface class RunningForward {
  /// Port actually bound (local for local/dynamic, server side for remote).
  int get port;
  Future<void> stop();
}

class ServerTransferProgress {
  const ServerTransferProgress({
    required this.bytes,
    required this.percent,
    required this.rate,
    required this.eta,
  });
  final int bytes;
  final int percent;
  final String rate;
  final String eta;
}

class ServerTransferResult {
  const ServerTransferResult({
    required this.tool,
    required this.exitCode,
    required this.cleanupOk,
  });
  final String tool;
  final int exitCode;

  /// The temp dir is gone from the source and the temporary key is gone from
  /// the destination.
  final bool cleanupOk;
}

/// Where the source host should send data. [host] is the address as the
/// SOURCE reaches it (it may differ from what the phone uses).
class TransferDestination {
  const TransferDestination({
    required this.host,
    this.port = 22,
    required this.username,
    this.password,
    required this.hostKeyOpenssh,
  });
  final String host;
  final int port;
  final String username;

  /// Null: key mode (needs a connection to the destination, which installs a
  /// temporary restricted key). Set: password-only destination (SSH_ASKPASS).
  final String? password;

  /// The destination's host key we already trust, `ssh-ed25519 AAAA...`.
  final String hostKeyOpenssh;
}

/// A server-to-server copy in progress. The data flows source to destination,
/// never through this device.
abstract interface class ServerTransfer {
  Stream<ServerTransferProgress> get progress;

  /// Completes with the result, or fails with [TransferDestUnreachable],
  /// [TransferMissingTool], [TransferFailed] or [TransferCancelled]. Cleanup
  /// (temp dir, temporary key) has run by then in every case.
  Future<ServerTransferResult> get result;
  void cancel();
}

class TransferDestUnreachable extends SshException {
  TransferDestUnreachable(this.host, this.port)
    : super('Destination $host:$port is not reachable from the source host');
  final String host;
  final int port;
}

class TransferMissingTool extends SshException {
  TransferMissingTool(this.tool)
    : super('Missing tool on the source host: $tool');
  final String tool;
}

class TransferFailed extends SshException {
  const TransferFailed(super.message);
}

class TransferCancelled extends SshException {
  const TransferCancelled() : super('Transfer cancelled');
}

/// Extra operations of the Rust-backed connection, beyond [SshConnection].
abstract interface class SshRemoteOps {
  Future<ExecOutput> exec(
    String command, {
    Duration timeout = const Duration(seconds: 60),
    Uint8List? stdin,
  });
  Future<RemoteOs> detectOs();

  /// Host key presented by the server at connect time.
  HostKeyInfo? get hostKey;

  Future<RunningForward> forwardLocal({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
    required String destHost,
    required int destPort,
  });
  Future<RunningForward> forwardRemote({
    String remoteBind = '127.0.0.1',
    int remotePort = 0,
    String localHost = '127.0.0.1',
    required int localPort,
  });

  /// SOCKS5 proxy on [bindHost]:[bindPort].
  Future<RunningForward> forwardDynamic({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
  });

  /// Copies [sourcePath] on this host to [destPath] on [dest] directly.
  /// [destination] is an open connection to the destination (required in key
  /// mode, ignored in password mode).
  ServerTransfer transferTo({
    required TransferDestination dest,
    SshConnection? destination,
    required String sourcePath,
    required String destPath,
    bool preferScp = false,
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/src/rust/api/common.dart' as rc;
import 'package:termiux/src/rust/api/error.dart';
import 'package:termiux/src/rust/api/sftp.dart' as rsftp;
import 'package:termiux/src/rust/api/ssh.dart' as rs;
import 'package:termiux/src/rust/api/transfer.dart' as rt;
import 'package:termiux/src/rust/frb_generated.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/rust_terminal_session.dart';
import 'package:termiux/terminal/terminal_session.dart';

/// Loads the Rust library. Call once before using any Rust-backed class.
Future<void> initRustCore() async {
  await RustLib.init();
}

/// Maps a Rust [TxError] to the Dart exception types.
SshException mapTxError(Object e) {
  if (e is! TxError) {
    return SshException(e.toString());
  }
  return switch (e) {
    TxError_AuthFailed() => const SshAuthFailed(),
    TxError_HostKeyRejected(
      :final host,
      :final port,
      :final keyType,
      :final fingerprint,
    ) =>
      SshHostKeyRejected(
        HostKeyInfo(
          host: host,
          port: port,
          keyType: keyType,
          fingerprint: fingerprint,
        ),
      ),
    TxError_PassphraseRequired() => const SshKeyPassphraseException(
      wrong: false,
    ),
    TxError_WrongPassphrase() => const SshKeyPassphraseException(wrong: true),
    TxError_DestUnreachable(:final host, :final port) =>
      TransferDestUnreachable(host, port),
    TxError_MissingTool(:final field0) => TransferMissingTool(field0),
    TxError_Transfer(:final field0) => TransferFailed(field0),
    TxError_Cancelled() => const TransferCancelled(),
    TxError_Connect(:final field0) ||
    TxError_Ssh(:final field0) ||
    TxError_Io(:final field0) ||
    TxError_Key(:final field0) ||
    TxError_Sftp(:final field0) ||
    TxError_Vault(:final field0) => SshException(field0),
  };
}

/// [SshConnector] backed by the Rust core (russh).
class RustSshConnector implements SshConnector {
  const RustSshConnector();

  static rs.SshEndpoint _endpoint(SshTarget t) => rs.SshEndpoint(
    host: t.host,
    port: t.port,
    keepaliveSecs: t.keepAlive.inSeconds,
    timeoutSecs: t.timeout.inSeconds,
  );

  static rs.SshAuth _auth(SshCredentials c) => rs.SshAuth(
    username: c.username,
    password: c.password,
    privateKeyPem: c.privateKeyPem,
    passphrase: c.passphrase,
  );

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
    KeyboardInteractiveHandler? keyboardInteractive,
  }) async {
    try {
      final session = await rs.sshConnect(
        endpoint: _endpoint(target),
        auth: _auth(credentials),
        jumps: [
          for (final j in target.jumps)
            rs.SshHop(
              endpoint: _endpoint(j.target),
              auth: _auth(j.credentials),
            ),
        ],
        verifyHostKey: (i) async {
          if (verifyHostKey == null) return false; // no verifier: reject
          return await verifyHostKey(
            HostKeyInfo(
              host: i.host,
              port: i.port,
              keyType: i.keyType,
              fingerprint: i.fingerprint,
            ),
          );
        },
        keyboardInteractive: (name, instructions, prompts) async {
          if (keyboardInteractive == null) return null; // no UI: cancel
          return await keyboardInteractive(name, instructions, [
            for (final p in prompts) KbdQuestion(p.text, echo: p.echo),
          ]);
        },
      );
      return RustSshConnection(session);
    } on TxError catch (e) {
      // A dismissed keyboard-interactive prompt is not a cancelled transfer.
      if (e is TxError_Cancelled) {
        throw const SshException('Authentication cancelled');
      }
      throw mapTxError(e);
    }
  }
}

class _Forward implements RunningForward {
  _Forward(this._h) : port = _h.port();
  final rs.ForwardHandle _h;
  @override
  final int port;
  @override
  Future<void> stop() => _h.stop();
}

class RustSshConnection implements SshConnection, SshRemoteOps {
  RustSshConnection(this.session);
  final rs.SshSession session;

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on TxError catch (e) {
      throw mapTxError(e);
    }
  }

  @override
  Future<TerminalSession> openShell({int cols = 80, int rows = 24}) =>
      _guard(() async {
        final h = await session.openShell(cols: cols, rows: rows);
        return RustTerminalSession(h);
      });

  @override
  Future<SftpClient> openSftp() => _guard(() async {
    return RustSftpClient(await rsftp.sftpOpen(session: session));
  });

  @override
  Future<void> get done => session.waitClosed();

  @override
  Future<void> close() => session.close();

  @override
  HostKeyInfo? get hostKey {
    final i = session.hostKey();
    if (i == null) return null;
    return HostKeyInfo(
      host: i.host,
      port: i.port,
      keyType: i.keyType,
      fingerprint: i.fingerprint,
    );
  }

  /// Full public key line of the host, for known_hosts files.
  String? get hostPublicKeyOpenssh => session.hostKey()?.publicKeyOpenssh;

  @override
  Future<ExecOutput> exec(
    String command, {
    Duration timeout = const Duration(seconds: 60),
    Uint8List? stdin,
  }) => _guard(() async {
    final r = await session.exec(
      command: command,
      stdin: stdin,
      timeoutSecs: timeout.inMilliseconds <= 0
          ? 0
          : (timeout.inMilliseconds + 999) ~/ 1000,
    );
    return ExecOutput(
      utf8.decode(r.stdout, allowMalformed: true),
      utf8.decode(r.stderr, allowMalformed: true),
      r.exitCode,
    );
  });

  @override
  Future<RemoteOs> detectOs() => _guard(() async {
    final o = await session.detectOs();
    return RemoteOs(o.osId, o.prettyName, o.arch);
  });

  @override
  Future<RunningForward> forwardLocal({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
    required String destHost,
    required int destPort,
  }) => _guard(
    () async => _Forward(
      await session.forwardLocal(
        bindHost: bindHost,
        bindPort: bindPort,
        destHost: destHost,
        destPort: destPort,
      ),
    ),
  );

  @override
  Future<RunningForward> forwardRemote({
    String remoteBind = '127.0.0.1',
    int remotePort = 0,
    String localHost = '127.0.0.1',
    required int localPort,
  }) => _guard(
    () async => _Forward(
      await session.forwardRemote(
        remoteBind: remoteBind,
        remotePort: remotePort,
        localHost: localHost,
        localPort: localPort,
      ),
    ),
  );

  @override
  Future<RunningForward> forwardDynamic({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
  }) => _guard(
    () async => _Forward(
      await session.forwardDynamic(bindHost: bindHost, bindPort: bindPort),
    ),
  );

  @override
  ServerTransfer transferTo({
    required TransferDestination dest,
    SshConnection? destination,
    required String sourcePath,
    required String destPath,
    bool preferScp = false,
  }) {
    final rustDest = destination is RustSshConnection
        ? destination.session
        : null;
    final cancel = rc.CancelToken();
    final stream = rt.transferServerToServer(
      source: session,
      destSession: rustDest,
      request: rt.TransferRequest(
        sourcePath: sourcePath,
        destPath: destPath,
        preferScp: preferScp,
        dest: rt.DestSpec(
          host: dest.host,
          port: dest.port,
          username: dest.username,
          auth: dest.password == null
              ? const rt.DestAuth.key()
              : rt.DestAuth.password(dest.password!),
          hostKeyOpenssh: dest.hostKeyOpenssh,
        ),
      ),
      cancel: cancel,
    );
    return _RustTransfer(stream, cancel);
  }
  @override
  Future<DetachedJob> startDetachedTransfer({
    required TransferDestination dest,
    SshConnection? destination,
    required List<String> sourcePaths,
    required String destPath,
    bool preferScp = false,
  }) => _guard(() async {
    final rustDest = destination is RustSshConnection
        ? destination.session
        : null;
    final h = await rt.transferStartDetached(
      source: session,
      destSession: rustDest,
      request: rt.DetachedRequest(
        sourcePaths: sourcePaths,
        destPath: destPath,
        preferScp: preferScp,
        dest: rt.DestSpec(
          host: dest.host,
          port: dest.port,
          username: dest.username,
          auth: dest.password == null
              ? const rt.DestAuth.key()
              : rt.DestAuth.password(dest.password!),
          hostKeyOpenssh: dest.hostKeyOpenssh,
        ),
      ),
    );
    return DetachedJob(tool: h.tool, tmp: h.tmp, marker: h.marker, pid: h.pid);
  });

  @override
  Future<DetachedProgress> pollDetachedTransfer(DetachedJob job) =>
      _guard(() async {
        final r = await rt.transferPollDetached(source: session, tmp: job.tmp);
        return DetachedProgress(
          status: switch (r.state) {
            rt.DetachedState.running => DetachedStatus.running,
            rt.DetachedState.finished => DetachedStatus.finished,
            rt.DetachedState.died => DetachedStatus.died,
            rt.DetachedState.gone => DetachedStatus.gone,
          },
          exitCode: r.exitCode,
          cleanupOk: r.cleanupOk,
          bytes: r.bytes.toInt(),
          percent: r.percent,
          rate: r.rate,
          eta: r.eta,
          tail: r.tail,
        );
      });

  @override
  Future<void> cancelDetachedTransfer(DetachedJob job) => _guard(
    () => rt.transferCancelDetached(source: session, tmp: job.tmp, pid: job.pid),
  );

  @override
  Future<bool> finalizeDetachedTransfer(
    DetachedJob job, {
    SshConnection? destination,
  }) => _guard(
    () => rt.transferFinalizeDetached(
      source: session,
      destSession: destination is RustSshConnection ? destination.session : null,
      tmp: job.tmp,
      marker: job.marker,
    ),
  );
}

class _RustTransfer implements ServerTransfer {
  _RustTransfer(Stream<rt.TransferEvent> events, this._cancel) {
    events.listen(
      (e) {
        switch (e) {
          case rt.TransferEvent_Started():
            _tool = e.tool;
          case rt.TransferEvent_Progress():
            _progress.add(
              ServerTransferProgress(
                bytes: e.bytes.toInt(),
                percent: e.percent,
                rate: e.rate,
                eta: e.eta,
              ),
            );
          case rt.TransferEvent_Log():
            break;
          case rt.TransferEvent_Finished():
            _finished = e;
        }
      },
      onError: (Object err) {
        if (!_result.isCompleted) _result.completeError(mapTxError(err));
        _progress.close();
      },
      onDone: () {
        if (!_result.isCompleted) {
          final f = _finished;
          if (f == null) {
            _result.completeError(const TransferFailed('Transfer ended early'));
          } else {
            _result.complete(
              ServerTransferResult(
                tool: _tool,
                exitCode: f.exitCode,
                cleanupOk: f.cleanupOk,
              ),
            );
          }
        }
        _progress.close();
      },
    );
    // Silence "unhandled" for callers who only watch progress.
    _result.future.ignore();
  }

  final rc.CancelToken _cancel;
  final _progress = StreamController<ServerTransferProgress>.broadcast();
  final _result = Completer<ServerTransferResult>();
  String _tool = '';
  rt.TransferEvent_Finished? _finished;

  @override
  Stream<ServerTransferProgress> get progress => _progress.stream;
  @override
  Future<ServerTransferResult> get result => _result.future;
  @override
  void cancel() => _cancel.cancel();
}

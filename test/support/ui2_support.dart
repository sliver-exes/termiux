import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/session/session_service.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_session.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';

/// In-memory SFTP that also supports chmod.
class ChmodSftp extends InMemorySftpClient implements SftpChmod {
  ChmodSftp({super.files});
  final List<(String, int)> chmods = [];
  @override
  Future<void> chmod(String path, int mode) async => chmods.add((path, mode));
}

class FakeServerTransfer implements ServerTransfer {
  // ignore: close_sinks
  final progressCtl = StreamController<ServerTransferProgress>.broadcast();
  final resultCompleter = Completer<ServerTransferResult>();
  bool cancelled = false;

  @override
  Stream<ServerTransferProgress> get progress => progressCtl.stream;

  @override
  Future<ServerTransferResult> get result => resultCompleter.future;

  @override
  void cancel() {
    cancelled = true;
    resultCompleter.completeError(const TransferCancelled());
  }
}

/// Connection with the Rust-only extras the UI uses.
class Ui2Connection implements SshConnection, SshRemoteOps, HostKeyOpenssh {
  Ui2Connection(this.sftp, {this.transferError});
  final ChmodSftp sftp;
  final Object? transferError;
  final List<FakeTerminalSession> shells = [];
  final _done = Completer<void>();
  final List<FakeServerTransfer> transfers = [];
  bool closed = false;

  @override
  String? get hostPublicKeyOpenssh => 'ssh-ed25519 AAAAFAKE';

  @override
  Future<TerminalSession> openShell({int cols = 80, int rows = 24}) async {
    final s = FakeTerminalSession()..resizes.add((cols, rows));
    shells.add(s);
    return s;
  }

  @override
  Future<SftpClient> openSftp() async => sftp;

  @override
  Future<void> get done => _done.future;

  /// Simulates the network dropping.
  void drop() {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> close() async {
    closed = true;
    drop();
  }

  @override
  Future<RemoteOs> detectOs() async =>
      const RemoteOs('ubuntu', 'Ubuntu 24.04 LTS', 'x86_64');

  @override
  HostKeyInfo? get hostKey => null;

  @override
  ServerTransfer transferTo({
    required TransferDestination dest,
    SshConnection? destination,
    required String sourcePath,
    required String destPath,
    bool preferScp = false,
  }) {
    if (transferError != null) throw transferError!;
    final t = FakeServerTransfer();
    transfers.add(t);
    return t;
  }

  /// Detached transfers started on this fake source.
  final List<List<String>> detachedStarts = [];
  DetachedProgress detachedNext = const DetachedProgress(
    status: DetachedStatus.running,
    percent: 40,
    rate: '10MB/s',
    eta: '0:01:00',
  );
  final List<DetachedJob> detachedCancelled = [];
  final List<DetachedJob> detachedFinalized = [];

  @override
  Future<DetachedJob> startDetachedTransfer({
    required TransferDestination dest,
    SshConnection? destination,
    required List<String> sourcePaths,
    required String destPath,
    bool preferScp = false,
  }) async {
    if (transferError != null) throw transferError!;
    detachedStarts.add([...sourcePaths, '->', dest.host, destPath]);
    return DetachedJob(
      tool: 'rsync',
      tmp: '/tmp/termiux-fake${detachedStarts.length}',
      marker: 'termiux-temp-fake',
      pid: 100 + detachedStarts.length,
    );
  }

  @override
  Future<DetachedProgress> pollDetachedTransfer(DetachedJob job) async =>
      detachedNext;

  @override
  Future<void> cancelDetachedTransfer(DetachedJob job) async =>
      detachedCancelled.add(job);

  @override
  Future<bool> finalizeDetachedTransfer(
    DetachedJob job, {
    SshConnection? destination,
  }) async {
    detachedFinalized.add(job);
    return true;
  }

  @override
  Future<ExecOutput> exec(
    String command, {
    Duration timeout = const Duration(seconds: 60),
    Uint8List? stdin,
  }) async => const ExecOutput('', '', 0);

  @override
  Future<RunningForward> forwardLocal({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
    required String destHost,
    required int destPort,
  }) => throw UnimplementedError();

  @override
  Future<RunningForward> forwardRemote({
    String remoteBind = '127.0.0.1',
    int remotePort = 0,
    String localHost = '127.0.0.1',
    required int localPort,
  }) => throw UnimplementedError();

  @override
  Future<RunningForward> forwardDynamic({
    String bindHost = '127.0.0.1',
    int bindPort = 0,
  }) => throw UnimplementedError();
}

/// Connector with a configurable password, host key and per-host files.
class Ui2Connector implements SshConnector {
  Ui2Connector({
    this.password = 'secret',
    this.fingerprint = 'SHA256:abc123',
    this.transferError,
    this.kbdRounds,
    this.kbdExpected = const [],
  });

  /// Keyboard-interactive server: one list of questions per round.
  final List<List<KbdQuestion>>? kbdRounds;
  final List<String> kbdExpected;
  final List<List<String>> kbdAnswers = [];
  final String password;
  final String fingerprint;
  final Object? transferError;
  final List<Ui2Connection> connections = [];
  int attempts = 0;
  Map<String, List<int>> files = {
    '/readme.txt': [104, 105],
    '/notes.txt': [110],
    '/data/a.bin': [1, 2, 3],
  };

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
    KeyboardInteractiveHandler? keyboardInteractive,
  }) async {
    attempts++;
    await Future<void>.delayed(Duration.zero);
    final info = HostKeyInfo(
      host: target.host,
      port: target.port,
      keyType: 'ssh-ed25519',
      fingerprint: fingerprint,
    );
    if (verifyHostKey == null || !await verifyHostKey(info)) {
      throw SshHostKeyRejected(info);
    }
    final rounds = kbdRounds;
    if (rounds != null) {
      final got = <String>[];
      for (final round in rounds) {
        final a = await keyboardInteractive?.call('Fake', 'Enter codes', round);
        if (a == null) throw const SshException('Authentication cancelled');
        kbdAnswers.add(a);
        got.addAll(a);
      }
      if (got.join('|') != kbdExpected.join('|')) throw const SshAuthFailed();
    } else if (credentials.password != password) {
      throw const SshAuthFailed();
    }
    final c = Ui2Connection(
      ChmodSftp(files: Map.of(files)),
      transferError: transferError,
    );
    connections.add(c);
    return c;
  }
}

class Ui2Env {
  Ui2Env(this.services, this.ssh, this.dir);
  final Services services;
  final Ui2Connector ssh;
  final Directory dir;
}

/// Builds Services with a real RecordStore in a temp dir (needs runAsync).
Future<Ui2Env> buildEnv(
  WidgetTester tester, {
  Ui2Connector? ssh,
  List<Host> hosts = const [],
  List<KnownHost> known = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final dir = Directory.systemTemp.createTempSync('termiux_ui2_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final connector = ssh ?? Ui2Connector();
  late Services services;
  final saved = <Host>[];
  await tester.runAsync(() async {
    final store = RecordStore(
      file: File('${dir.path}/s'),
      secrets: MemorySecretStore(),
      writeDelay: Duration.zero,
    );
    await store.open();
    services = Services(
      store: store,
      rclone: RcloneRunner(
        configPath: '${dir.path}/r.conf',
        locator: () async => null,
      ),
      ssh: connector,
    );
    for (final h in hosts) {
      saved.add(await services.hosts.save(h));
    }
    for (final k in known) {
      await services.knownHosts.save(k);
    }
  });
  Services.forTest(services);
  SessionManager.forTest(
    SessionManager(service: SessionServiceBridge(enabled: false)),
  );
  hostsOut = saved;
  return Ui2Env(services, connector, dir);
}

List<Host> hostsOut = [];

Widget wrap(Widget child) => MaterialApp(home: child);

/// Opens a page through a button, so route and sheet code has a navigator.
Widget launcher(void Function(BuildContext) onTap) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: ElevatedButton(
          key: const Key('launch'),
          onPressed: () => onTap(context),
          child: const Text('go'),
        ),
      ),
    ),
  ),
);

Future<void> settle(WidgetTester tester, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_session.dart';

/// In-memory test doubles for the interfaces the Rust core will implement.
/// Production code must not import this library.

/// A terminal that echoes what is written (plus a `$ ` prompt after Enter)
/// and records writes and resizes.
class FakeTerminalSession implements TerminalSession {
  FakeTerminalSession({this.greeting = 'fake shell\r\n\$ '});

  final String greeting;
  final _out = StreamController<Uint8List>();
  final _done = Completer<void>();
  final List<Uint8List> written = <Uint8List>[];
  final List<(int, int)> resizes = <(int, int)>[];
  bool closed = false;

  /// What [exitStatus] reports (set before ending the shell to fake `exit`).
  @override
  int? exitStatus;

  /// Ends the stream as if the shell exited with [code] (null: the
  /// connection dropped without a status).
  Future<void> endRemote({int? code}) async {
    exitStatus = code;
    await _out.close();
    if (!_done.isCompleted) {
      _done.complete();
    }
  }

  String get writtenText => utf8.decode([for (final w in written) ...w]);

  @override
  Stream<Uint8List> get output => _out.stream;

  /// Pushes remote output as if the server sent it.
  void emit(String text) => _out.add(Uint8List.fromList(utf8.encode(text)));

  /// Pushes [greeting]. Call after the screen subscribed.
  void sendGreeting() => emit(greeting);

  @override
  void write(Uint8List bytes) {
    written.add(bytes);
    final text = utf8.decode(bytes, allowMalformed: true);
    emit(text.replaceAll('\r', '\r\n\$ '));
  }

  @override
  void resize(int cols, int rows) => resizes.add((cols, rows));

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    if (closed) {
      return;
    }
    closed = true;
    await _out.close();
    if (!_done.isCompleted) {
      _done.complete();
    }
  }
}

class FakeSshConnection implements SshConnection {
  FakeSshConnection(this.sftp);

  final InMemorySftpClient sftp;
  final List<FakeTerminalSession> shells = <FakeTerminalSession>[];
  final _done = Completer<void>();

  @override
  Future<TerminalSession> openShell({int cols = 80, int rows = 24}) async {
    final shell = FakeTerminalSession()..resizes.add((cols, rows));
    shells.add(shell);
    return shell;
  }

  @override
  Future<SftpClient> openSftp() async => sftp;

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    if (!_done.isCompleted) {
      _done.complete();
    }
  }
}

/// Accepts [validPassword] for [validUser] (any user when null) and offers
/// [hostKey] to the verifier, like a real server would.
class FakeSshConnector implements SshConnector {
  FakeSshConnector({
    this.validUser,
    this.validPassword = 'secret',
    this.hostKeyFingerprint = 'SHA256:fakefingerprint',
    this.kbdRounds,
    this.kbdExpected = const [],
  });

  /// When set, the server uses keyboard-interactive instead of a password:
  /// each entry is one round of questions, sent to the connect's handler.
  final List<List<KbdQuestion>>? kbdRounds;

  /// Expected answers, flattened over all rounds.
  final List<String> kbdExpected;

  /// What the handler answered, per round (test inspection only).
  final List<List<String>> kbdAnswers = <List<String>>[];

  final String? validUser;
  final String validPassword;
  final String hostKeyFingerprint;
  final List<SshTarget> connects = <SshTarget>[];
  late final FakeSshConnection lastConnection;

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshCredentials credentials, {
    HostKeyVerifier? verifyHostKey,
    KeyboardInteractiveHandler? keyboardInteractive,
  }) async {
    connects.add(target);
    final info = HostKeyInfo(
      host: target.host,
      port: target.port,
      keyType: 'ssh-ed25519',
      fingerprint: hostKeyFingerprint,
    );
    if (verifyHostKey == null || !await verifyHostKey(info)) {
      throw SshHostKeyRejected(info);
    }
    final userOk = validUser == null || credentials.username == validUser;
    final rounds = kbdRounds;
    if (rounds != null) {
      final got = <String>[];
      for (final round in rounds) {
        final answers = await keyboardInteractive?.call(
          'Fake server',
          'Two-factor login',
          round,
        );
        if (answers == null) {
          throw const SshException(
            'Keyboard-interactive authentication cancelled',
          );
        }
        kbdAnswers.add(answers);
        got.addAll(answers);
      }
      if (!userOk || got.join('\u0000') != kbdExpected.join('\u0000')) {
        throw const SshAuthFailed();
      }
      return lastConnection = FakeSshConnection(InMemorySftpClient());
    }
    if (!userOk || credentials.password != validPassword) {
      throw const SshAuthFailed();
    }
    return lastConnection = FakeSshConnection(InMemorySftpClient());
  }
}

/// A tiny in-memory filesystem. Directories end implicitly: `/a/b.txt`
/// makes `/a` exist.
class InMemorySftpClient implements SftpClient {
  InMemorySftpClient({Map<String, List<int>>? files})
    : _files = {...?files},
      _dirs = {'/'};

  final Map<String, List<int>> _files;
  final Set<String> _dirs;

  static String _norm(String path) {
    final parts = <String>[];
    for (final s in path.split('/')) {
      if (s.isEmpty || s == '.') {
        continue;
      }
      s == '..' ? (parts.isEmpty ? null : parts.removeLast()) : parts.add(s);
    }
    return '/${parts.join('/')}';
  }

  static String _parent(String path) {
    final i = path.lastIndexOf('/');
    return i <= 0 ? '/' : path.substring(0, i);
  }

  bool _isDir(String path) =>
      _dirs.contains(path) ||
      _files.keys.any((f) => f.startsWith(path == '/' ? '/' : '$path/'));

  @override
  Future<List<SftpEntry>> list(String path) async {
    final dir = _norm(path);
    if (!_isDir(dir)) {
      throw SftpException('No such directory: $dir');
    }
    final prefix = dir == '/' ? '/' : '$dir/';
    final names = <String, SftpEntry>{};
    for (final d in _dirs) {
      if (d != dir && d.startsWith(prefix)) {
        final name = d.substring(prefix.length).split('/').first;
        names[name] = SftpEntry(name: name, isDirectory: true);
      }
    }
    for (final e in _files.entries) {
      if (e.key.startsWith(prefix)) {
        final rest = e.key.substring(prefix.length);
        final name = rest.split('/').first;
        names[name] = rest.contains('/')
            ? SftpEntry(name: name, isDirectory: true)
            : SftpEntry(name: name, isDirectory: false, size: e.value.length);
      }
    }
    return names.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<SftpEntry> stat(String path) async {
    final p = _norm(path);
    final file = _files[p];
    if (file != null) {
      return SftpEntry(
        name: p.split('/').last,
        isDirectory: false,
        size: file.length,
      );
    }
    if (_isDir(p)) {
      return SftpEntry(name: p.split('/').last, isDirectory: true);
    }
    throw SftpException('No such file: $p');
  }

  @override
  Stream<Uint8List> read(String path, {int offset = 0}) async* {
    final data = _files[_norm(path)];
    if (data == null) {
      throw SftpException('No such file: $path');
    }
    yield Uint8List.fromList(data.sublist(offset));
  }

  @override
  Future<void> write(
    String path,
    Stream<List<int>> data, {
    void Function(int written)? onProgress,
  }) async {
    final bytes = <int>[];
    await for (final chunk in data) {
      bytes.addAll(chunk);
      onProgress?.call(bytes.length);
    }
    _files[_norm(path)] = bytes;
  }

  @override
  Future<void> mkdir(String path) async {
    final p = _norm(path);
    if (!_isDir(_parent(p))) {
      throw SftpException('No such directory: ${_parent(p)}');
    }
    _dirs.add(p);
  }

  @override
  Future<void> remove(String path) async {
    final p = _norm(path);
    if (_files.remove(p) != null) {
      return;
    }
    if (_dirs.contains(p) && (await list(p)).isEmpty) {
      _dirs.remove(p);
      return;
    }
    throw SftpException('Cannot remove $p');
  }

  @override
  Future<void> rename(String from, String to) async {
    final a = _norm(from);
    final data = _files.remove(a);
    if (data == null) {
      throw SftpException('No such file: $a');
    }
    _files[_norm(to)] = data;
  }

  @override
  Future<void> close() async {}
}

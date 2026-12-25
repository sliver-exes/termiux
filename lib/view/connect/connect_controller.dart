import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';

enum ConnectStep { resolving, connecting, hostKey, authenticating, shell }

enum StepStatus { pending, active, done, failed }

/// A prompt the connect sheet has to show. Answer through [complete].
sealed class ConnectPrompt {
  ConnectPrompt();
}

class HostKeyPrompt extends ConnectPrompt {
  HostKeyPrompt(this.info, this.previous);
  final HostKeyInfo info;

  /// The key trusted before; non-null means the key CHANGED.
  final KnownHost? previous;
  bool get isMismatch => previous != null;
  final Completer<bool> result = Completer<bool>();
}

enum SecretKind { password, passphrase }

class SecretPrompt extends ConnectPrompt {
  SecretPrompt(this.kind, this.subject, {this.wrong = false});
  final SecretKind kind;
  final String subject;
  final bool wrong;
  final Completer<String?> result = Completer<String?>();
}

class KbdIntPrompt extends ConnectPrompt {
  KbdIntPrompt(this.name, this.instructions, this.questions);
  final String name;
  final String instructions;
  final List<KbdQuestion> questions;
  final Completer<List<String>?> result = Completer<List<String>?>();
}

/// Drives one connect: resolve credentials, connect, verify the host key,
/// authenticate, open the shell or SFTP. The sheet observes it.
class ConnectController extends ChangeNotifier {
  ConnectController({
    required this.host,
    required this.kind,
    this.existing,
    Services? services,
    SessionManager? manager,
  }) : services = services ?? Services.instance,
       manager = manager ?? SessionManager.instance;

  final Host host;
  final SessionKind kind;

  /// Reconnecting this session instead of creating a new one.
  final AppSession? existing;
  final Services services;
  final SessionManager manager;

  final Map<ConnectStep, StepStatus> steps = {
    for (final s in ConnectStep.values) s: StepStatus.pending,
  };
  ConnectPrompt? prompt;
  String? error;
  bool running = false;
  bool _cancelled = false;
  bool _disposed = false;
  String? _typedPassword;
  bool _askPasswordNext = false;
  bool _wrongPassword = false;

  bool get failed => error != null;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _set(ConnectStep s, StepStatus st) {
    steps[s] = st;
    notifyListeners();
  }

  void _reset() {
    for (final s in ConnectStep.values) {
      steps[s] = StepStatus.pending;
    }
    error = null;
    prompt = null;
  }

  void cancel() {
    _cancelled = true;
    _answerCancel();
  }

  void _answerCancel() {
    final p = prompt;
    switch (p) {
      case HostKeyPrompt():
        if (!p.result.isCompleted) p.result.complete(false);
      case SecretPrompt():
        if (!p.result.isCompleted) p.result.complete(null);
      case KbdIntPrompt():
        if (!p.result.isCompleted) p.result.complete(null);
      case null:
        break;
    }
  }

  Future<T> _ask<T>(ConnectPrompt p, Future<T> future) {
    prompt = p;
    notifyListeners();
    return future.whenComplete(() {
      prompt = null;
      notifyListeners();
    });
  }

  /// Answers the host key prompt.
  void answerHostKey(bool trust) {
    final p = prompt;
    if (p is HostKeyPrompt && !p.result.isCompleted) p.result.complete(trust);
  }

  void answerSecret(String? value) {
    final p = prompt;
    if (p is SecretPrompt && !p.result.isCompleted) p.result.complete(value);
  }

  void answerKbd(List<String>? values) {
    final p = prompt;
    if (p is KbdIntPrompt && !p.result.isCompleted) p.result.complete(values);
  }

  /// For connectors that support keyboard-interactive auth: shows the
  /// questions and returns the answers (null when cancelled).
  Future<List<String>?> askKeyboardInteractive(
    String name,
    String instructions,
    List<KbdQuestion> questions,
  ) {
    final p = KbdIntPrompt(name, instructions, questions);
    return _ask(p, p.result.future);
  }

  /// "Start over" after a failure: the next run asks for the password again
  /// when the failure was a wrong one.
  Future<AppSession?> restart() {
    _askPasswordNext = _wrongPassword;
    return start();
  }

  /// Runs the connect. Returns the connected session, or null on failure or
  /// cancel (see [error]).
  Future<AppSession?> start() async {
    if (running) return null;
    running = true;
    _cancelled = false;
    _reset();
    notifyListeners();
    var step = ConnectStep.resolving;
    try {
      _set(ConnectStep.resolving, StepStatus.active);
      var creds = services.credentials.resolve(
        host,
        passwordOverride: _typedPassword,
      );
      final needPassword =
          _askPasswordNext ||
          (creds.password == null && creds.privateKeyPem == null);
      if (needPassword) {
        final p = SecretPrompt(
          SecretKind.password,
          '${creds.username}@${host.address}',
          wrong: _askPasswordNext,
        );
        final typed = await _ask(p, p.result.future);
        if (typed == null) throw const SshException('Cancelled');
        _typedPassword = typed;
        creds = services.credentials.resolve(host, passwordOverride: typed);
      }
      _askPasswordNext = false;
      final jumps = _resolveJumps();
      _set(ConnectStep.resolving, StepStatus.done);

      step = ConnectStep.connecting;
      _set(step, StepStatus.active);
      final verifier = TofuHostKeyVerifier(services.knownHosts, (
        info,
        previous,
      ) async {
        _set(ConnectStep.connecting, StepStatus.done);
        _set(ConnectStep.hostKey, StepStatus.active);
        final hp = HostKeyPrompt(info, previous);
        final trusted = await _ask(hp, hp.result.future);
        if (trusted) {
          _set(ConnectStep.hostKey, StepStatus.done);
          _set(ConnectStep.authenticating, StepStatus.active);
        } else {
          _set(ConnectStep.hostKey, StepStatus.failed);
        }
        return trusted;
      });
      final target = SshTarget(
        host: host.address,
        port: host.port,
        keepAlive: host.keepAlive,
        jumps: jumps,
      );
      SshConnection conn;
      while (true) {
        try {
          conn = await services.ssh.connect(
            target,
            creds,
            verifyHostKey: verifier.call,
            keyboardInteractive: askKeyboardInteractive,
          );
          break;
        } on SshKeyPassphraseException catch (e) {
          final p = SecretPrompt(
            SecretKind.passphrase,
            host.label.isEmpty ? host.address : host.label,
            wrong: e.wrong,
          );
          final pass = await _ask(p, p.result.future);
          if (pass == null) throw const SshException('Cancelled');
          creds = SshCredentials(
            username: creds.username,
            password: creds.password,
            privateKeyPem: creds.privateKeyPem,
            passphrase: pass,
          );
          steps[ConnectStep.authenticating] = StepStatus.active;
          notifyListeners();
        }
      }
      for (final s in [
        ConnectStep.connecting,
        ConnectStep.hostKey,
        ConnectStep.authenticating,
      ]) {
        steps[s] = StepStatus.done;
      }

      if (_cancelled) {
        await conn.close();
        throw const SshException('Cancelled');
      }

      step = ConnectStep.shell;
      _set(step, StepStatus.active);
      final session = existing ?? manager.create(host, kind);
      if (kind == SessionKind.terminal) {
        final shell = await conn.openShell();
        session.attach(conn, shellSession: shell);
      } else {
        final sftp = await conn.openSftp();
        session.attach(conn, sftpClient: sftp);
      }
      _set(step, StepStatus.done);
      _wrongPassword = false;
      session.typedPassword = _typedPassword ?? session.typedPassword;
      unawaited(_detectOs(conn));
      return session;
    } on Object catch (e) {
      if (_cancelled) {
        error = 'Cancelled';
      } else if (e is SshAuthFailed) {
        _wrongPassword = true;
        error = 'Wrong password or key. Authentication failed.';
      } else if (e is SshHostKeyRejected) {
        error = e.info.fingerprint.isEmpty
            ? e.message
            : 'Host key not trusted. The connection was blocked.';
      } else {
        error = '$e';
      }
      if (e is SshAuthFailed || e is SshKeyPassphraseException) {
        steps[ConnectStep.connecting] = StepStatus.done;
        steps[ConnectStep.hostKey] = StepStatus.done;
        steps[ConnectStep.authenticating] = StepStatus.failed;
      } else if (!steps.values.contains(StepStatus.failed)) {
        steps[step] = StepStatus.failed;
      }
      notifyListeners();
      return null;
    } finally {
      running = false;
      notifyListeners();
    }
  }

  List<SshJump> _resolveJumps() => resolveJumps(services, host);

  /// First successful connect: store the OS on the host record.
  Future<void> _detectOs(SshConnection conn) async {
    final Object c = conn;
    if (host.osId != null || c is! SshRemoteOps) return;
    try {
      final os = await c.detectOs();
      // Quick-connect hosts (empty id) and hosts deleted mid-connect have no
      // record to update; never create one here.
      if (host.id.isEmpty) return;
      final current = services.hosts.get(host.id);
      if (current == null) return;
      await services.hosts.save(
        current.copyWith(osId: os.osId, prettyName: os.prettyName),
      );
    } on Object {
      // Detection is best effort.
    }
  }
}

/// Jump hosts of [host], outermost first. Throws when a jump host was deleted
/// or the chain loops or is too long, rather than connecting without it.
List<Host> jumpChain(Host? Function(String id) lookup, Host host) {
  final chain = <Host>[];
  var next = host.jumpHostId;
  while (next != null) {
    final j = lookup(next);
    if (j == null) {
      throw const SshException('Jump host was removed');
    }
    if (j.id == host.id || chain.any((c) => c.id == j.id)) {
      throw const SshException('Jump hosts loop back on themselves');
    }
    if (chain.length >= 5) {
      throw const SshException('Too many jump hosts');
    }
    chain.insert(0, j);
    next = j.jumpHostId;
  }
  return chain;
}

/// Jump host chain of [host] (outermost first), with stored credentials.
List<SshJump> resolveJumps(Services services, Host host) => [
  for (final j in jumpChain(services.hosts.get, host))
    SshJump(
      SshTarget(host: j.address, port: j.port, keepAlive: j.keepAlive),
      services.credentials.resolve(j),
    ),
];

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart';

import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_session.dart';

enum SessionKind { terminal, sftp }

enum SessionStatus { connecting, connected, dropped, closed }

/// One open session: a terminal shell or an SFTP browser on one SSH
/// connection. Owns the xterm [Terminal] so the screen buffer survives tab
/// switches; the views only observe it.
class AppSession extends ChangeNotifier {
  AppSession({required this.id, required this.host, required this.kind}) {
    if (kind == SessionKind.terminal) {
      terminal = Terminal(
        maxLines: terminalScrollbackDefault,
        platform: TerminalTargetPlatform.android,
        onOutput: (data) {
          final out = inputFilter?.call(data) ?? data;
          shell?.write(Uint8List.fromList(utf8.encode(out)));
        },
        onResize: (cols, rows, _, _) => shell?.resize(cols, rows),
      );
    }
  }

  final String id;
  Host host;
  final SessionKind kind;

  /// Set by the visible terminal pane to apply armed Ctrl/Alt to typed text.
  String Function(String data)? inputFilter;

  /// Only for [SessionKind.terminal].
  late final Terminal terminal;

  SessionStatus status = SessionStatus.connecting;
  SshConnection? connection;
  TerminalSession? shell;
  SftpClient? sftp;
  String? lastError;
  final DateTime startedAt = DateTime.now();

  StreamSubscription<String>? _out;
  int _generation = 0;
  bool _ownsConnection = true;

  String get title => host.label.isEmpty ? host.address : host.label;
  bool get isTerminal => kind == SessionKind.terminal;
  bool get isLive => status == SessionStatus.connected;

  /// Binds a freshly opened connection (and shell, for terminals).
  void attach(
    SshConnection conn, {
    TerminalSession? shellSession,
    SftpClient? sftpClient,
    bool ownsConnection = true,
  }) {
    _ownsConnection = ownsConnection;
    unawaited(_out?.cancel());
    final old = shell;
    if (old != null) {
      unawaited(old.close());
    }
    final gen = ++_generation;
    connection = conn;
    shell = shellSession;
    sftp = sftpClient;
    lastError = null;
    status = SessionStatus.connected;
    if (shellSession != null) {
      _out = shellSession.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(terminal.write);
      unawaited(shellSession.done.then((_) => _drop(gen, 'Connection closed')));
    }
    unawaited(conn.done.then((_) => _drop(gen, 'Connection lost')));
    notifyListeners();
  }

  void _drop(int gen, String why) {
    if (gen != _generation || status != SessionStatus.connected) {
      return;
    }
    status = SessionStatus.dropped;
    lastError = why;
    notifyListeners();
  }

  /// Marks the session as dropped (used when an operation finds it dead).
  void markDropped(String why) => _drop(_generation, why);

  void markConnecting() {
    status = SessionStatus.connecting;
    notifyListeners();
  }

  /// Closes everything. The session cannot be reused afterwards.
  Future<void> close() async {
    if (status == SessionStatus.closed) {
      return;
    }
    _generation++;
    status = SessionStatus.closed;
    await _out?.cancel();
    try {
      await shell?.close();
      await sftp?.close();
      if (_ownsConnection) await connection?.close();
    } on Object {
      // Already gone.
    }
    notifyListeners();
  }
}

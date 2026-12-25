import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/reconnect_policy.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_session.dart';
import 'package:termiux/terminal/termux_glue.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';
import 'package:xterm/xterm.dart';

enum SessionKind { terminal, sftp }

enum SessionStatus { connecting, connected, dropped, closed }

enum ReconnectPhase { idle, waiting, connecting, gaveUp, stopped }

/// Progress of the silent auto-reconnect, shown as a small banner in the tab.
class ReconnectState {
  const ReconnectState(this.phase, {this.attempt = 0, this.delay});
  static const idle = ReconnectState(ReconnectPhase.idle);

  final ReconnectPhase phase;

  /// 1-based number of the current or upcoming attempt.
  final int attempt;

  /// Wait before the attempt, while [phase] is waiting.
  final Duration? delay;

  bool get active =>
      phase == ReconnectPhase.waiting || phase == ReconnectPhase.connecting;
}

/// How the last connection ended.
class DropInfo {
  const DropInfo(this.why, this.reason, {this.exitStatus});
  final String why;
  final DisconnectReason reason;
  final int? exitStatus;
}

/// One open session: a terminal shell or an SFTP browser on one SSH
/// connection. Owns the xterm [Terminal] so the screen buffer survives tab
/// switches; the views only observe it. On Android the Termux view's emulator
/// is kept per session id as well.
class AppSession extends ChangeNotifier {
  AppSession({
    required this.id,
    required this.host,
    required this.kind,
    @visibleForTesting bool? nativeOutput,
    @visibleForTesting DateTime Function()? clock,
  }) : _nativeOutput = nativeOutput ?? useTermuxTerminalView,
       _clock = clock ?? DateTime.now {
    if (kind == SessionKind.terminal) {
      terminal = Terminal(
        maxLines: terminalScrollbackDefault,
        platform: TerminalTargetPlatform.android,
        // On Android the native Termux view answers terminal queries (DA, CPR)
        // and sends the keys, and this emulator is not fed at all (previews
        // are replayed from the raw history), so it never replies.
        onOutput: _nativeOutput
            ? null
            : (data) {
                final out = inputFilter?.call(data) ?? data;
                if (out.isEmpty) return;
                shell?.write(Uint8List.fromList(utf8.encode(out)));
              },
        onResize: (cols, rows, _, _) => resizePty(cols, rows),
      );
      // Replies the native emulator makes while the tab has no view.
      if (useTermuxTerminalView) {
        TermuxSessions.listen(id, (data) => shell?.write(data));
      }
    }
  }

  final String id;
  Host host;

  /// True when the native Termux view renders this session. The Dart xterm
  /// [terminal] then stays empty: output is parsed once, natively.
  final bool _nativeOutput;
  final DateTime Function() _clock;

  bool _disposed = false;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _resizeTimer?.cancel();
    _flushTimer?.cancel();
    _flushTimer = null;
    _batch.clear();
    _batchBytes = 0;
    _previewWatchers = 0;
    _previewTick.dispose();
    super.dispose();
  }

  /// A late callback (a close that outlived its timeout) must not notify a
  /// disposed notifier.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Drops the captured shell output (the session was removed).
  void clearRawHistory() {
    _rawHistory.clear();
    _rawHistoryBytes = 0;
  }

  Timer? _resizeTimer;
  (int, int)? _sentSize;

  /// The latest size reported by the visible view (xterm or native Termux),
  /// used to open a reconnected shell at the right size.
  (int, int)? lastViewSize;

  /// Sends the SSH window-change once the view size has settled (about
  /// 120 ms), not on every frame of the keyboard animation. The same size is
  /// never sent twice.
  void resizePty(int cols, int rows) {
    lastViewSize = (cols, rows);
    _resizeTimer?.cancel();
    _resizeTimer = Timer(const Duration(milliseconds: 120), () {
      if (status == SessionStatus.closed || _sentSize == (cols, rows)) return;
      _sentSize = (cols, rows);
      shell?.resize(cols, rows);
    });
  }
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

  /// Folder shown by this SFTP tab; kept up to date by the browser so
  /// "Transfer to..." can list it as the destination.
  String sftpPath = '/';

  /// How the connection last ended (null while connected).
  DropInfo? lastDrop;

  /// Auto-reconnect progress; written by the reconnect controller.
  ReconnectState reconnect = ReconnectState.idle;

  /// Password typed at connect time (memory only), reused by auto-reconnect.
  String? typedPassword;
  final DateTime startedAt = DateTime.now();

  StreamSubscription<String>? _out;

  /// True once a native (Termux) session exists for this tab. From then on
  /// the output goes to it directly, with or without a view, and a view
  /// created after a tab switch re-attaches it.
  bool get nativeSession => _nativeSession;
  set nativeSession(bool value) {
    // Going live (or dead) means the replay covers every byte recorded so
    // far, so what is still waiting for a flush would arrive twice.
    if (value != _nativeSession) _dropBatch();
    _nativeSession = value;
  }

  bool _nativeSession = false;

  /// Raw shell output, capped. Replayed into a new native session: the first
  /// view of the tab, or after the native session was lost.
  static const rawHistoryLimit = 512 * 1024;
  final Queue<Uint8List> _rawHistory = Queue<Uint8List>();
  int _rawHistoryBytes = 0;
  bool _rawTrimmed = false;

  /// Read-only view, oldest chunk first. Not a copy: iterate it at once, do
  /// not hold it across an await while output keeps arriving.
  Iterable<Uint8List> get rawHistory => _rawHistory;

  /// What to replay into a fresh native session, as one buffer. After a trim
  /// the oldest chunk may begin inside an escape sequence or a multibyte
  /// character, so the replay starts after the first newline kept.
  Uint8List replayBytes() {
    final all = BytesBuilder(copy: false);
    for (final c in _rawHistory) {
      all.add(c);
    }
    final bytes = all.takeBytes();
    if (!_rawTrimmed) return bytes;
    final nl = bytes.indexOf(0x0a);
    if (nl < 0) return bytes;
    return Uint8List.sublistView(bytes, nl + 1);
  }

  // ----- Batched writes to the native session -----

  /// One platform-channel call carries at most this much.
  static const nativeBatchLimit = 64 * 1024;

  /// Output is flushed at the latest after about one frame.
  static const nativeBatchDelay = Duration(milliseconds: 8);

  final List<Uint8List> _batch = [];
  int _batchBytes = 0;
  Timer? _flushTimer;

  void _queueNative(Uint8List chunk) {
    _batch.add(chunk);
    _batchBytes += chunk.length;
    if (_batchBytes >= nativeBatchLimit) {
      _flushNative();
    } else {
      _flushTimer ??= Timer(nativeBatchDelay, _flushNative);
    }
  }

  void _flushNative() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_batch.isEmpty) return;
    final data = _batch.length == 1 ? _batch.first : _concat(_batch);
    _dropBatch();
    if (!_nativeSession) return;
    unawaited(
      TermuxSessions.write(id, data).then((ok) {
        if (!ok) nativeSession = false;
      }),
    );
  }

  void _dropBatch() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _batch.clear();
    _batchBytes = 0;
  }

  static Uint8List _concat(List<Uint8List> parts) {
    final out = BytesBuilder(copy: false);
    parts.forEach(out.add);
    return out.takeBytes();
  }

  // ----- Preview for the connections tab -----

  static const previewReplayBytes = 64 * 1024;
  static const previewMinInterval = Duration(seconds: 1);
  static const previewLines = 9;

  int _previewWatchers = 0;
  final ValueNotifier<int> _previewTick = ValueNotifier<int>(0);
  int _rawVersion = 0;
  int _previewVersion = -1;
  DateTime? _previewAt;
  String _previewText = '';

  /// Fires on new output while somebody [watchPreview]s. The listener
  /// should throttle; [previewText] itself rebuilds at most once a second.
  Listenable get previewChanges => _previewTick;

  /// Output is only announced to [previewChanges] while a preview is shown.
  void watchPreview() => _previewWatchers++;
  void unwatchPreview() {
    if (_previewWatchers > 0) _previewWatchers--;
  }

  /// The last lines of the screen. With the native view this is a small
  /// xterm fed from the last 64 KiB of raw output, cached; with the xterm
  /// view the live buffer is read.
  String previewText() {
    if (!isTerminal) return '';
    if (!_nativeOutput) return _lastLines(terminal);
    final now = _clock();
    final at = _previewAt;
    if (_previewVersion == _rawVersion ||
        (at != null && now.difference(at) < previewMinInterval)) {
      return _previewText;
    }
    _previewAt = now;
    _previewVersion = _rawVersion;
    final size = lastViewSize;
    final t = Terminal(maxLines: 100)..resize(size?.$1 ?? 80, 40);
    t.write(utf8.decode(_previewTail(), allowMalformed: true));
    return _previewText = _lastLines(t);
  }

  /// How often the tile should ask [previewText] again.
  Duration get previewInterval =>
      _nativeOutput ? previewMinInterval : const Duration(milliseconds: 250);

  /// The last [previewReplayBytes] of raw output, from the first newline on.
  Uint8List _previewTail() {
    final parts = <Uint8List>[];
    var total = 0;
    for (final c in _rawHistory.toList().reversed) {
      parts.add(c);
      total += c.length;
      if (total >= previewReplayBytes) break;
    }
    final all = _concat(parts.reversed.toList());
    if (!_rawTrimmed && total == _rawHistoryBytes) {
      return all;
    }
    final nl = all.indexOf(0x0a);
    return nl < 0 ? all : Uint8List.sublistView(all, nl + 1);
  }

  static String _lastLines(Terminal t) {
    final b = t.buffer;
    final start = b.height > 40 ? b.height - 40 : 0;
    final lines = b
        .getText(
          BufferRangeLine(
            CellOffset(0, start),
            CellOffset(b.viewWidth - 1, b.height - 1),
          ),
        )
        .split('\n')
        .map((l) => l.trimRight())
        .toList();
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines
        .skip(lines.length > previewLines ? lines.length - previewLines : 0)
        .join('\n');
  }

  @visibleForTesting
  void recordForTest(Uint8List chunk) => _recordRaw(chunk);

  Uint8List _recordRaw(Uint8List chunk) {
    _rawHistory.add(chunk);
    _rawHistoryBytes += chunk.length;
    while (_rawHistoryBytes > rawHistoryLimit && _rawHistory.length > 1) {
      _rawHistoryBytes -= _rawHistory.removeFirst().length;
      _rawTrimmed = true;
    }
    _rawVersion++;
    if (_nativeSession) _queueNative(chunk);
    if (_previewWatchers > 0) _previewTick.value++;
    return chunk;
  }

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
    final oldConn = connection;
    final oldSftp = sftp;
    final oldOwned = _ownsConnection;
    _ownsConnection = ownsConnection;
    unawaited(_out?.cancel());
    final old = shell;
    if (old != null) {
      unawaited(old.close());
    }
    // A manual reconnect replaces the connection while the old transport may
    // still be up (shell ended, SSH alive): close what this session owned.
    if (oldSftp != null && !identical(oldSftp, sftpClient)) {
      unawaited(_closeQuietly(oldSftp.close));
    }
    if (oldOwned && oldConn != null && !identical(oldConn, conn)) {
      unawaited(_closeQuietly(oldConn.close));
    }
    final gen = ++_generation;
    connection = conn;
    shell = shellSession;
    _sentSize = null;
    sftp = sftpClient;
    lastError = null;
    lastDrop = null;
    status = SessionStatus.connected;
    if (shellSession != null) {
      final raw = shellSession.output.map(_recordRaw);
      _out = _nativeOutput
          // The native view parses the bytes; parsing them here too would
          // double the work on the UI isolate.
          ? raw.map((_) => '').listen(null)
          : raw
                .cast<List<int>>()
                .transform(const Utf8Decoder(allowMalformed: true))
                .listen((text) {
                  terminal.write(text);
                  // The tick from _recordRaw came before the text reached the
                  // screen; tell the preview again now that it has.
                  if (_previewWatchers > 0) _previewTick.value++;
                });
      unawaited(_shellEnded(gen, shellSession, conn));
    }
    unawaited(
      conn.done.then(
        (_) => _drop(gen, 'Connection lost', DisconnectReason.transport),
      ),
    );
    notifyListeners();
  }

  static Future<void> _closeQuietly(Future<void> Function() close) async {
    try {
      await close();
    } on Object {
      // Already gone.
    }
  }

  /// How long the connection gets to report itself closed after the shell
  /// stream ended without an exit status, before that is read as the remote
  /// side ending the shell (not a network drop).
  static const shellEndGrace = Duration(seconds: 2);

  Future<void> _shellEnded(
    int gen,
    TerminalSession shell,
    SshConnection conn,
  ) async {
    await shell.done;
    if (gen != _generation) return;
    final code = shell.exitStatus;
    if (code != null) {
      _drop(gen, 'Connection closed', DisconnectReason.remoteExit, code);
      return;
    }
    var lost = false;
    await conn.done
        .then((_) => lost = true)
        .timeout(shellEndGrace, onTimeout: () => false);
    if (gen != _generation) return;
    _drop(
      gen,
      lost ? 'Connection lost' : 'Connection closed',
      lost ? DisconnectReason.transport : DisconnectReason.remoteEnded,
    );
  }

  void _drop(int gen, String why, DisconnectReason reason, [int? exitStatus]) {
    if (gen != _generation || status != SessionStatus.connected) {
      return;
    }
    status = SessionStatus.dropped;
    lastError = why;
    lastDrop = DropInfo(why, reason, exitStatus: exitStatus);
    notifyListeners();
  }

  /// Marks a connected session as lost right now (its network went away), so
  /// the reconnect logic takes over without waiting for keepalive timeouts.
  void dropNow() =>
      _drop(_generation, 'Connection lost', DisconnectReason.transport);

  /// Shows [text] in the terminal as if the remote side had sent it, and keeps
  /// it in the raw history so the native Termux view gets it too.
  void writeLocal(String text) {
    if (!_nativeOutput) terminal.write(text);
    _recordRaw(Uint8List.fromList(utf8.encode(text)));
  }

  /// Updates the auto-reconnect progress; [error] replaces the banner text.
  void setReconnect(ReconnectState state, {String? error}) {
    reconnect = state;
    if (error != null) lastError = error;
    notifyListeners();
  }

  /// Closes everything. The session cannot be reused afterwards.
  Future<void> close() async {
    if (status == SessionStatus.closed) {
      return;
    }
    _generation++;
    status = SessionStatus.closed;
    _resizeTimer?.cancel();
    typedPassword = null;
    _dropBatch();
    if (useTermuxTerminalView) {
      TermuxSessions.unlisten(id);
      unawaited(TermuxSessions.release(id));
    }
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

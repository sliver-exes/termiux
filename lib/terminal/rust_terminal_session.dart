import 'dart:async';
import 'dart:typed_data';

import 'package:termiux/src/rust/api/ssh.dart' as rs;
import 'package:termiux/terminal/terminal_session.dart';

/// [TerminalSession] over a Rust SSH shell (pty, xterm-256color).
class RustTerminalSession implements TerminalSession {
  RustTerminalSession(this._shell) {
    // Subscribe at once so early output is buffered until the screen listens.
    _shell.output().listen(
      _out.add,
      onError: _out.addError,
      onDone: () {
        if (!_done.isCompleted) _done.complete();
        _out.close();
      },
    );
  }

  final rs.ShellHandle _shell;
  final _out = StreamController<Uint8List>();
  final _done = Completer<void>();

  @override
  Stream<Uint8List> get output => _out.stream;

  @override
  void write(Uint8List bytes) => _shell.write(data: bytes);

  @override
  void resize(int cols, int rows) => _shell.resize(cols: cols, rows: rows);

  @override
  int? get exitStatus => _shell.exitStatus();

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> close() async {
    _shell.close();
    await _done.future.timeout(const Duration(seconds: 3), onTimeout: () {});
  }
}

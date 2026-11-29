import 'dart:typed_data';

/// One interactive terminal stream, whatever is behind it: an SSH shell (the
/// Rust core), a local pty, a test fake. The terminal screen only knows this.
abstract interface class TerminalSession {
  /// Bytes from the remote side (stdout and stderr merged). Single
  /// subscription; ends when the session ends.
  Stream<Uint8List> get output;

  /// Sends keystrokes or pasted text (already UTF-8 encoded).
  void write(Uint8List bytes);

  /// Tells the remote pty the visible size in character cells.
  void resize(int cols, int rows);

  /// Exit status the remote shell reported, once [done] completed; null when
  /// the stream ended without one (the connection dropped, or [close]).
  int? get exitStatus;

  /// Completes when the session ended (remote exit, drop, or [close]).
  Future<void> get done;

  Future<void> close();
}

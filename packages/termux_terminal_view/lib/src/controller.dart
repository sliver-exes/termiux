import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';

/// Terminal size in character cells.
@immutable
class TermuxTerminalSize {
  const TermuxTerminalSize(this.cols, this.rows);
  final int cols;
  final int rows;

  @override
  bool operator ==(Object other) =>
      other is TermuxTerminalSize && other.cols == cols && other.rows == rows;

  @override
  int get hashCode => Object.hash(cols, rows);

  @override
  String toString() => '${cols}x$rows';
}

/// Drives one [TermuxTerminalView]: remote output in with [write], user input
/// out through [onInput]. Create it before the view; it buffers until the
/// native view exists.
///
/// With a [sessionId] the native emulator outlives the view: a later view
/// created for the same id shows the same screen and scrollback (see
/// [sessionReused]) and [TermuxSessions] feeds it while no view exists.
class TermuxTerminalController {
  TermuxTerminalController({
    TermuxTerminalConfig config = const TermuxTerminalConfig(),
    this.sessionId,
  }) : _config = config {
    if (sessionId == null) _reused.complete(false);
  }

  /// Names the native session kept across views, or null for a view-bound one.
  final String? sessionId;

  final Completer<bool> _reused = Completer<bool>();

  /// Completes once the native view exists: true when it re-attached a
  /// session that already holds output, false when the session is new and
  /// the caller has to feed what it wants shown.
  Future<bool> get sessionReused => _reused.future;

  TermuxTerminalConfig _config;
  MethodChannel? _channel;
  final Queue<Uint8List> _pendingWrites = Queue<Uint8List>();
  int _pendingBytes = 0;
  static const _maxPendingBytes = 1024 * 1024;
  bool _disposed = false;

  final _input = StreamController<Uint8List>.broadcast();
  final _resize = StreamController<TermuxTerminalSize>.broadcast();
  final _selection = StreamController<bool>.broadcast();
  final _title = StreamController<String?>.broadcast();
  final _fontSize = StreamController<double>.broadcast();
  final _modifierUsed = StreamController<TermuxModifierKey>.broadcast();
  final _remoteCopied = StreamController<int>.broadcast();

  // Last known state, for synchronous reads.
  TermuxTerminalSize? _size;
  bool _selecting = false;
  TermuxModifier _ctrl = TermuxModifier.off;
  TermuxModifier _alt = TermuxModifier.off;

  /// The configuration last applied; use [updateConfig] to change it.
  TermuxTerminalConfig get config => _config;

  /// True once the native view exists.
  bool get isAttached => _channel != null;

  /// What the user typed, pasted, or what the emulator answered (already
  /// UTF-8 encoded, Ctrl/Alt applied): send it to the remote side.
  Stream<Uint8List> get onInput => _input.stream;

  /// The size in cells changed (also fired when the emulator is first sized).
  Stream<TermuxTerminalSize> get onResize => _resize.stream;

  /// Text selection started (true) or ended (false).
  Stream<bool> get onSelectionChanged => _selection.stream;

  /// The remote set a new window title (OSC 0/2).
  Stream<String?> get onTitleChanged => _title.stream;

  /// A pinch gesture changed the font size (logical px). Already applied to the
  /// view; persist it if you want it remembered.
  Stream<double> get onFontSizeChanged => _fontSize.stream;

  /// The native side used up a sticky modifier set with [setModifiers].
  Stream<TermuxModifierKey> get onModifierUsed => _modifierUsed.stream;

  /// The remote side wrote the clipboard (OSC 52) and it was allowed; the
  /// value is the length of the copied text in characters. Fires after the
  /// clipboard was set, so a notice can say what happened.
  Stream<int> get onRemoteCopied => _remoteCopied.stream;

  TermuxTerminalSize? get size => _size;
  int get cols => _size?.cols ?? 80;
  int get rows => _size?.rows ?? 24;
  bool get isSelecting => _selecting;

  // ----- Remote side -----

  /// Remote output (UTF-8 bytes, escape sequences and all) into the emulator.
  void write(Uint8List data) {
    if (_disposed || data.isEmpty) {
      return;
    }
    final channel = _channel;
    if (channel == null) {
      _pendingWrites.add(data);
      _pendingBytes += data.length;
      // Keep the newest output only, so a detached view cannot grow this forever.
      while (_pendingBytes > _maxPendingBytes && _pendingWrites.length > 1) {
        _pendingBytes -= _pendingWrites.removeFirst().length;
      }
      return;
    }
    unawaited(_invoke<void>('write', data));
  }

  // ----- Configuration -----

  /// Applies [config]; only the changed settings reach the native view.
  /// (`scrollback` only counts before the view is created.)
  Future<void> updateConfig(TermuxTerminalConfig config) async {
    final old = _config;
    _config = config;
    final diff = config.diffFrom(old);
    if (diff.isNotEmpty) {
      await _invoke<void>('configure', diff);
    }
  }

  /// Font size in logical px.
  Future<void> setFontSize(double size) =>
      updateConfig(_config.copyWith(fontSize: size));

  /// A bundled .ttf, as a Flutter asset key.
  Future<void> setTypeface(String assetKey) =>
      updateConfig(_config.copyWith(typefaceAsset: assetKey));

  Future<void> setColors(TermuxTerminalColors colors) =>
      updateConfig(_config.copyWith(colors: colors));

  Future<void> setCursorStyle(TermuxCursorStyle style) =>
      updateConfig(_config.copyWith(cursorStyle: style));

  /// 0 turns blinking off; otherwise 100-2000 ms.
  Future<void> setCursorBlinkRate(int ms) =>
      updateConfig(_config.copyWith(cursorBlinkRate: ms));

  Future<void> setBoldAsBright(bool value) =>
      updateConfig(_config.copyWith(boldAsBright: value));

  Future<void> setBell(TermuxBell bell) =>
      updateConfig(_config.copyWith(bell: bell));

  // ----- Input -----

  /// Arms the sticky modifiers the next soft-keyboard key picks up (Termux's
  /// `readControlKey`/`readAltKey`). The native side reports one-shot use
  /// through [onModifierUsed].
  Future<void> setModifiers({TermuxModifier? ctrl, TermuxModifier? alt}) {
    _ctrl = ctrl ?? _ctrl;
    _alt = alt ?? _alt;
    return _invoke<void>('setModifiers', {
      'ctrl': _ctrl.index,
      'alt': _alt.index,
    });
  }

  /// Encodes [key] with the emulator's own key handling and sends it through
  /// [onInput]. Returns false when the key has no encoding.
  Future<bool> sendKey(
    TermuxKey key, {
    bool ctrl = false,
    bool alt = false,
  }) async {
    final ok = await _invoke<bool>('sendKey', {
      'key': key.name,
      'ctrl': ctrl,
      'alt': alt,
    });
    return ok ?? false;
  }

  // ----- Selection, clipboard, scrolling, keyboard -----

  /// Copies the selected text to the clipboard, ends the selection and returns
  /// the text (null when nothing was selected).
  Future<String?> copySelection() => _invoke<String>('copySelection');

  /// Pastes the clipboard (bracketed paste when the app asked for it).
  Future<void> paste() => _invoke<void>('paste');

  Future<void> clearSelection() => _invoke<void>('clearSelection');

  Future<void> scrollToBottom() => _invoke<void>('scrollToBottom');

  /// Full terminal reset (like `reset`).
  Future<void> reset() => _invoke<void>('reset');

  /// Tells the native session the remote ended; later input is dropped.
  Future<void> markFinished() => _invoke<void>('finish');

  Future<void> showKeyboard() => _invoke<void>('showKeyboard');

  Future<void> hideKeyboard() => _invoke<void>('hideKeyboard');

  // ----- Plumbing -----

  Future<T?> _invoke<T>(String method, [Object? args]) async {
    final channel = _channel;
    if (channel == null || _disposed) {
      return null;
    }
    try {
      return await channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('termux_terminal_view: $method failed: ${e.message}');
      return null;
    }
  }

  /// Called by the view once the native side exists.
  void attachView(int viewId) {
    attachChannel(MethodChannel('$viewType/view_$viewId'));
  }

  /// Shared with tests, which pass a mocked channel.
  @visibleForTesting
  void attachChannel(MethodChannel channel) {
    _channel?.setMethodCallHandler(null);
    _channel = channel;
    channel.setMethodCallHandler(_onNative);
    final pending = List<Uint8List>.of(_pendingWrites);
    _pendingWrites.clear();
    _pendingBytes = 0;
    for (final data in pending) {
      write(data);
    }
    if (_ctrl != TermuxModifier.off || _alt != TermuxModifier.off) {
      unawaited(setModifiers());
    }
    if (!_reused.isCompleted) {
      unawaited(
        _invoke<bool>('sessionState').then((reused) {
          if (!_reused.isCompleted) _reused.complete(reused ?? false);
        }),
      );
    }
  }

  /// Called by the view when the native view goes away.
  void detachView() {
    _channel?.setMethodCallHandler(null);
    _channel = null;
  }

  static const viewType = 'com.sliverexes.termux_terminal_view';

  Future<Object?> _onNative(MethodCall call) async {
    switch (call.method) {
      case 'input':
        _input.add(Uint8List.fromList((call.arguments as List).cast<int>()));
      case 'resize':
        final a = (call.arguments as List).cast<int>();
        _size = TermuxTerminalSize(a[0], a[1]);
        _resize.add(_size!);
      case 'selection':
        _selecting = call.arguments as bool;
        _selection.add(_selecting);
      case 'title':
        _title.add(call.arguments as String?);
      case 'fontSizeStep':
        // Termux's pinch: one step per +-10 %. Clamp and apply here.
        final next = (call.arguments as num).toDouble().clamp(
          minFontSize,
          maxFontSize,
        );
        if (next != _config.fontSize) {
          unawaited(setFontSize(next));
          _fontSize.add(next);
        }
      case 'remoteCopied':
        _remoteCopied.add((call.arguments as num).toInt());
      case 'modifierUsed':
        final which = call.arguments as String;
        if (which == 'ctrl') {
          if (_ctrl == TermuxModifier.once) _ctrl = TermuxModifier.off;
        } else {
          if (_alt == TermuxModifier.once) _alt = TermuxModifier.off;
        }
        _modifierUsed.add(
          which == 'ctrl' ? TermuxModifierKey.ctrl : TermuxModifierKey.alt,
        );
      default:
        break;
    }
    return null;
  }

  /// Pinch zoom limits (logical px).
  double minFontSize = 8;
  double maxFontSize = 28;

  void dispose() {
    _disposed = true;
    detachView();
    _pendingWrites.clear();
    _pendingBytes = 0;
    unawaited(_input.close());
    unawaited(_resize.close());
    unawaited(_selection.close());
    unawaited(_title.close());
    unawaited(_fontSize.close());
    unawaited(_modifierUsed.close());
    unawaited(_remoteCopied.close());
  }
}

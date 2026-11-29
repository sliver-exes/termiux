import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';
import 'package:xterm/xterm.dart';

import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/terminal/pinch_zoom.dart';
import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/terminal/extra_keys_bar.dart';
import 'package:termiux/terminal/terminal_session.dart';
import 'package:termiux/terminal/termux_glue.dart';
import 'package:termiux/view/terminal_visuals.dart';

enum _Conn { connecting, connected, disconnected }

/// Opens the session once the view has a size (cols x rows in cells).
typedef TerminalSessionOpener =
    Future<TerminalSession> Function(int cols, int rows);

/// A terminal for any [TerminalSession]: xterm view (Android: Termux's own
/// TerminalView, see termux_glue.dart), the extra-keys bar and
/// pty resize. The session comes from [open], so the screen knows nothing
/// about SSH (the Rust core plugs in behind the opener). Key handling (sticky Ctrl/Alt, special keys) follows PVE Manager's
/// local terminal screen (MIT, Canary233).
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key, required this.title, required this.open});

  final String title;
  final TerminalSessionOpener open;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final _repo = AppSettingsRepository.instance;
  final _controller = TerminalController();
  final _focusNode = FocusNode();
  final _viewKey = GlobalKey<TerminalViewState>();
  final _ctrl = StickyModifier();
  final _alt = StickyModifier();
  late final Terminal _terminal;
  // Android only: Termux's TerminalView takes the place of the xterm view.
  final bool _termux = useTermuxTerminalView;
  final _termuxController = TermuxTerminalController();
  final List<StreamSubscription<Object?>> _termuxSubs = [];
  bool _prefsLoaded = false;

  TerminalSession? _session;
  StreamSubscription<Object?>? _outSub;
  _Conn _state = _Conn.connecting;
  String? _status;
  bool _disposed = false;

  TerminalThemeChoice _themeChoice = TerminalThemeChoice.terminalBlack;
  TerminalFont _font = TerminalFont.defaultFont;
  double _fontSize = terminalFontSizeDefault;
  double _zoomStartSize = terminalFontSizeDefault;
  bool _brightBold = true;

  bool get _inputEnabled => _state == _Conn.connected;

  @override
  void initState() {
    super.initState();
    _terminal = Terminal(
      maxLines: terminalScrollbackDefault,
      platform: TerminalTargetPlatform.android,
      onOutput: _onTerminalOutput,
      onResize: (cols, rows, _, _) => _session?.resize(cols, rows),
    );
    if (_termux) {
      _termuxController
        ..minFontSize = terminalFontSizeMin
        ..maxFontSize = terminalFontSizeMax;
      _termuxSubs.addAll([
        _termuxController.onInput.listen(_onNativeInput),
        _termuxController.onResize.listen(
          (s) => _session?.resize(s.cols, s.rows),
        ),
        _termuxController.onFontSizeChanged.listen(_onNativeFontSize),
        _termuxController.onModifierUsed.listen(_onNativeModifierUsed),
      ]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        unawaited(_loadPrefsAndConnect());
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_outSub?.cancel());
    unawaited(_session?.close());
    for (final sub in _termuxSubs) {
      unawaited(sub.cancel());
    }
    _termuxController.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadPrefsAndConnect() async {
    try {
      final choice = await _repo.getTerminalTheme();
      final font = await _repo.getTerminalFont();
      final size = await _repo.getTerminalFontSize();
      final bold = await _repo.getBrightBold();
      if (mounted) {
        setState(() {
          _themeChoice = choice;
          _font = font;
          _fontSize = size;
          _brightBold = bold;
        });
      }
    } on Object {
      // Keep the defaults.
    }
    if (mounted) {
      setState(() => _prefsLoaded = true);
    }
    await _connect();
  }

  Future<void> _connect() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _state = _Conn.connecting;
      _status = null;
    });
    try {
      final session = await widget.open(
        _termux ? _termuxController.cols : _terminal.viewWidth,
        _termux ? _termuxController.rows : _terminal.viewHeight,
      );
      if (_disposed) {
        unawaited(session.close());
        return;
      }
      _session = session;
      _outSub = _termux
          ? session.output.listen(_termuxController.write)
          : session.output
                .cast<List<int>>()
                .transform(const Utf8Decoder(allowMalformed: true))
                .listen(_terminal.write);
      unawaited(session.done.then((_) => _onClosed('Connection closed')));
      if (mounted) {
        setState(() => _state = _Conn.connected);
        _focusKeyboard();
      }
    } on Object catch (e) {
      _onClosed('$e');
    }
  }

  void _onClosed(String message) {
    if (_disposed || !mounted) {
      return;
    }
    setState(() {
      _state = _Conn.disconnected;
      _status = message;
    });
  }

  // Terminal output (soft-keyboard text, hardware keys): a single typed
  // character picks up the armed Ctrl/Alt of the extra-keys row.
  void _onTerminalOutput(String data) {
    if (data.runes.length == 1 && (_ctrl.active || _alt.active)) {
      final ctrl = _ctrl.consume();
      final alt = _alt.consume();
      if (mounted) {
        setState(() {});
      }
      _sendInput(applyModifiersToText(data, ctrl: ctrl, alt: alt));
      return;
    }
    _sendInput(data);
  }

  // Termux view: the native side already applied sticky Ctrl/Alt and encoded
  // keys with the emulator's own handling, so the bytes go straight out.
  void _onNativeInput(Uint8List bytes) {
    if (_inputEnabled) {
      _session?.write(bytes);
    }
  }

  void _onNativeFontSize(double size) {
    if (mounted) {
      setState(() => _fontSize = size);
    }
    unawaited(_repo.setTerminalFontSize(size).catchError((Object _) {}));
  }

  void _onNativeModifierUsed(TermuxModifierKey key) {
    if (key == TermuxModifierKey.ctrl) {
      _ctrl.consume();
    } else {
      _alt.consume();
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _syncModifiers() {
    if (_termux) {
      unawaited(
        _termuxController.setModifiers(
          ctrl: termuxModifierFor(_ctrl.state),
          alt: termuxModifierFor(_alt.state),
        ),
      );
    }
  }

  TermuxTerminalConfig _termuxConfig(TerminalTheme theme) =>
      TermuxTerminalConfig(
        fontSize: _fontSize,
        typefaceAsset: termuxTypefaceAsset(_font),
        colors: termuxColorsFromTheme(theme),
        boldAsBright: _brightBold,
        scrollback: terminalScrollbackDefault,
      );

  void _sendInput(String data) {
    if (_inputEnabled) {
      _session?.write(Uint8List.fromList(utf8.encode(data)));
    }
  }

  void _sendSpecialKey(TerminalSpecialKey key) {
    if (!_inputEnabled) {
      return;
    }
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _syncModifiers();
    if (_termux) {
      unawaited(
        _termuxController.sendKey(termuxKeyFor(key), ctrl: ctrl, alt: alt),
      );
    } else {
      _sendInput(
        specialKeySequence(
          key,
          ctrl: ctrl,
          alt: alt,
          applicationCursor: _terminal.cursorKeysMode,
        ),
      );
    }
    _focusKeyboard(clearSelection: false);
  }

  void _sendShortcutText(String text) {
    if (!_inputEnabled) {
      return;
    }
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _syncModifiers();
    _sendInput(applyModifiersToText(text, ctrl: ctrl, alt: alt));
    _focusKeyboard(clearSelection: false);
  }

  void _tapCtrl() {
    if (_inputEnabled) {
      setState(_ctrl.tap);
      _syncModifiers();
      _focusKeyboard(clearSelection: false);
    }
  }

  void _tapAlt() {
    if (_inputEnabled) {
      setState(_alt.tap);
      _syncModifiers();
      _focusKeyboard(clearSelection: false);
    }
  }

  void _focusKeyboard({bool clearSelection = true}) {
    if (!_inputEnabled) {
      return;
    }
    if (_termux) {
      if (clearSelection) {
        unawaited(_termuxController.clearSelection());
      }
      unawaited(_termuxController.showKeyboard());
      return;
    }
    if (clearSelection) {
      _controller.clearSelection();
    }
    _viewKey.currentState?.requestKeyboard();
  }

  void _hideKeyboard() {
    if (_termux) {
      unawaited(_termuxController.hideKeyboard());
      return;
    }
    _viewKey.currentState?.closeKeyboard();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  void _toggleKeyboard() {
    if (!_inputEnabled || MediaQuery.viewInsetsOf(context).bottom > 0) {
      _hideKeyboard();
      return;
    }
    _focusKeyboard(clearSelection: false);
  }

  void _zoomStart() => _zoomStartSize = _fontSize;

  void _zoomUpdate(double scale) {
    final next = zoomedTerminalFontSize(_zoomStartSize, scale);
    if (next != _fontSize) {
      setState(() => _fontSize = next);
    }
  }

  void _zoomEnd() {
    unawaited(_repo.setTerminalFontSize(_fontSize).catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = buildTerminalThemeFor(_themeChoice, colorScheme);
    if (_termux && _prefsLoaded) {
      // Idempotent: only changed settings reach the native view.
      unawaited(_termuxController.updateConfig(_termuxConfig(theme)));
    }
    return Scaffold(
      backgroundColor: theme.background,
      appBar: GlassAppBar(
        backgroundColor: theme.background,
        title: Text(widget.title),
        actions: [
          if (_state == _Conn.disconnected)
            IconButton(
              tooltip: 'Reconnect',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _reconnect,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  IgnorePointer(
                    ignoring: _state == _Conn.connecting,
                    child: _termux
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: _prefsLoaded
                                ? TermuxTerminalView(
                                    controller: _termuxController,
                                  )
                                : const SizedBox.shrink(),
                          )
                        : RepaintBoundary(
                            child: PinchZoomDetector(
                              onStart: _zoomStart,
                              onScale: _zoomUpdate,
                              onEnd: _zoomEnd,
                              child: TerminalView(
                                _terminal,
                                key: _viewKey,
                                controller: _controller,
                                focusNode: _focusNode,
                                autofocus: _inputEnabled,
                                theme: theme,
                                boldAsBright: _brightBold,
                                textScaler: TextScaler.noScaling,
                                textStyle: TerminalStyle(
                                  fontSize: _fontSize,
                                  height: 1.18,
                                  fontFamily: _font.family,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                keyboardType: TextInputType.visiblePassword,
                                cursorType: TerminalCursorType.block,
                                alwaysShowCursor: true,
                                deleteDetection: true,
                              ),
                            ),
                          ),
                  ),
                  if (_state == _Conn.connecting)
                    const Center(child: CircularProgressIndicator())
                  else if (_status != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 12,
                      child: Material(
                        color: terminalStatusBannerBackgroundColor(colorScheme),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            _status!,
                            style: TextStyle(
                              color: terminalStatusBannerForegroundColor(
                                colorScheme,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_state != _Conn.connecting)
              TerminalExtraKeysBar(
                ctrl: _ctrl.state,
                alt: _alt.state,
                onKey: _sendSpecialKey,
                onText: _sendShortcutText,
                onToggleCtrl: _tapCtrl,
                onToggleAlt: _tapAlt,
                onFocusKeyboard: _focusKeyboard,
                onToggleKeyboard: _toggleKeyboard,
              ),
          ],
        ),
      ),
    );
  }

  void _reconnect() {
    unawaited(_outSub?.cancel());
    unawaited(_session?.close());
    _session = null;
    unawaited(_connect());
  }
}

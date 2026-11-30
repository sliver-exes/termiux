import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';
import 'package:xterm/xterm.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/view/terminal/settled_keyboard_inset.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/terminal/paste_guard.dart';
import 'package:termiux/core/terminal/pinch_zoom.dart';
import 'package:termiux/core/terminal/shortcuts.dart';
import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/terminal/extra_keys_bar.dart';
import 'package:termiux/terminal/terminal_session.dart';
import 'package:termiux/terminal/termux_glue.dart';
import 'package:termiux/view/terminal_visuals.dart';

/// The xterm view of one [AppSession] with the two-row extra-keys bar
/// (`lib/terminal/extra_keys_bar.dart`, used unchanged), pinch zoom, the
/// saved font/theme settings and the reconnect banner. The buffer lives in
/// the session, so switching tabs loses nothing. Key handling follows PVE
/// Manager's local terminal screen (MIT, Canary233).
class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.onReconnect,
  });

  final AppSession session;
  final VoidCallback onReconnect;

  @override
  State<TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<TerminalPane> {
  final _repo = AppSettingsRepository.instance;
  final _controller = TerminalController();
  final _focusNode = FocusNode();
  final _viewKey = GlobalKey<TerminalViewState>();
  final _ctrl = StickyModifier();
  final _alt = StickyModifier();

  // Android: Termux's own terminal view (native long-press selection with
  // handles and the Copy/Paste menu). Elsewhere: xterm.
  final bool _termux = useTermuxTerminalView;
  final _termuxController = TermuxTerminalController();
  final List<StreamSubscription<Object?>> _termuxSubs = [];
  bool _prefsLoaded = false;
  TerminalSession? _sizedShell;

  TerminalThemeChoice _themeChoice = TerminalThemeChoice.terminalBlack;
  TerminalFont _font = TerminalFont.defaultFont;
  double _fontSize = terminalFontSizeDefault;
  double _zoomStartSize = terminalFontSizeDefault;
  bool _brightBold = true;

  AppSession get s => widget.session;
  bool get _inputEnabled => s.isLive;

  @override
  void initState() {
    super.initState();
    s.inputFilter = _applyArmedModifiers;
    if (_termux) {
      _termuxController
        ..minFontSize = terminalFontSizeMin
        ..maxFontSize = terminalFontSizeMax;
      // Replay what the session already received (tab switch), then follow.
      for (final chunk in s.rawHistory) {
        _termuxController.write(chunk);
      }
      _termuxSubs.addAll([
        s.rawOutput.listen(_termuxController.write),
        _termuxController.onInput.listen(_onNativeInput),
        _termuxController.onResize.listen((z) => s.resizePty(z.cols, z.rows)),
        _termuxController.onFontSizeChanged.listen(_onNativeFontSize),
        _termuxController.onModifierUsed.listen(_onNativeModifierUsed),
      ]);
      _sizedShell = s.shell;
      s.addListener(_syncShellSize);
    }
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    unawaited(_loadPrefs());
  }

  // Ctrl+Shift+C / Ctrl+Shift+V from a hardware keyboard.
  bool _onHardwareKey(KeyEvent e) {
    if (e is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    final kb = HardwareKeyboard.instance;
    final hit = terminalShortcutFor(
      e.logicalKey,
      ctrl: kb.isControlPressed,
      shift: kb.isShiftPressed,
      alt: kb.isAltPressed,
    );
    switch (hit?.action) {
      case ShortcutAction.copy:
        unawaited(_copySelection());
      case ShortcutAction.paste:
        unawaited(_pasteClipboard());
      default:
        return false;
    }
    return true;
  }

  Future<void> _copySelection() async {
    String? text;
    if (_termux) {
      text = await _termuxController.copySelection();
    } else {
      final sel = _controller.selection;
      if (sel != null) text = s.terminal.buffer.getText(sel);
    }
    if (text != null && text.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  Future<void> _pasteClipboard() async {
    if (!_inputEnabled) return;
    if (_termux) {
      await _termuxController.paste();
      return;
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) s.terminal.paste(text);
  }

  // A new shell (connect, reconnect) opens at the xterm size; tell it the
  // native view's size.
  void _syncShellSize() {
    final shell = s.shell;
    if (shell != null && !identical(shell, _sizedShell)) {
      _sizedShell = shell;
      shell.resize(_termuxController.cols, _termuxController.rows);
    }
  }

  // Termux view: the native side already applied sticky Ctrl/Alt and encoded
  // keys with the emulator's own handling, so the bytes go straight out.
  void _onNativeInput(Uint8List bytes) {
    if (!_inputEnabled) return;
    final text = utf8.decode(bytes, allowMalformed: true);
    if (isRiskyPaste(text)) {
      unawaited(_confirmPaste(text));
      return;
    }
    s.shell?.write(bytes);
  }

  // A paste with line breaks would run every line at once: ask first.
  Future<void> _confirmPaste(String data) async {
    final choice = await confirmMultiLinePaste(context, data);
    if (choice == null || !mounted) return;
    _sendInput(choice == PasteChoice.paste ? data : pasteWithoutEnter(data));
  }

  void _onNativeFontSize(double size) {
    if (mounted) setState(() => _fontSize = size);
    unawaited(_repo.setTerminalFontSize(size).catchError((Object _) {}));
  }

  void _onNativeModifierUsed(TermuxModifierKey key) {
    if (key == TermuxModifierKey.ctrl) {
      _ctrl.consume();
    } else {
      _alt.consume();
    }
    if (mounted) setState(() {});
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

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    if (s.inputFilter == _applyArmedModifiers) s.inputFilter = null;
    if (_termux) {
      s.removeListener(_syncShellSize);
      for (final sub in _termuxSubs) {
        unawaited(sub.cancel());
      }
      _termuxController.dispose();
    }
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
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
    if (mounted) setState(() => _prefsLoaded = true);
  }

  // Soft-keyboard text and hardware keys: a single typed character picks up
  // the armed Ctrl/Alt of the extra-keys row.
  String _applyArmedModifiers(String data) {
    if (isRiskyPaste(data)) {
      unawaited(_confirmPaste(data));
      return '';
    }
    if (data.runes.length == 1 && (_ctrl.active || _alt.active)) {
      final ctrl = _ctrl.consume();
      final alt = _alt.consume();
      if (mounted) setState(() {});
      return applyModifiersToText(data, ctrl: ctrl, alt: alt);
    }
    return data;
  }

  // Light tick for extra-key taps (the bar itself stays unchanged).
  void _tick() => unawaited(HapticFeedback.selectionClick());

  void _sendInput(String data) {
    if (_inputEnabled) {
      s.shell?.write(Uint8List.fromList(utf8.encode(data)));
    }
  }

  void _sendSpecialKey(TerminalSpecialKey key) {
    if (!_inputEnabled) return;
    _tick();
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
          applicationCursor: s.terminal.cursorKeysMode,
        ),
      );
    }
    _focusKeyboard(clearSelection: false);
  }

  void _sendShortcutText(String text) {
    if (!_inputEnabled) return;
    _tick();
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _syncModifiers();
    _sendInput(applyModifiersToText(text, ctrl: ctrl, alt: alt));
    _focusKeyboard(clearSelection: false);
  }

  void _tapCtrl() {
    if (_inputEnabled) {
      _tick();
      setState(_ctrl.tap);
      _syncModifiers();
      _focusKeyboard(clearSelection: false);
    }
  }

  void _tapAlt() {
    if (_inputEnabled) {
      _tick();
      setState(_alt.tap);
      _syncModifiers();
      _focusKeyboard(clearSelection: false);
    }
  }

  void _focusKeyboard({bool clearSelection = true}) {
    if (!_inputEnabled) return;
    if (_termux) {
      if (clearSelection) unawaited(_termuxController.clearSelection());
      unawaited(_termuxController.showKeyboard());
      return;
    }
    if (clearSelection) _controller.clearSelection();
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
    if (next != _fontSize) setState(() => _fontSize = next);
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
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final connecting = s.status == SessionStatus.connecting;
        final dropped = s.status == SessionStatus.dropped;
        // Built once per session change and reused by every keyboard-inset
        // frame, so the terminal view is not reconfigured while it animates.
        final body = RepaintBoundary(child: Stack(
                  children: [
                    IgnorePointer(
                      ignoring: connecting,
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
                            s.terminal,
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
                    if (connecting)
                      const Center(child: CircularProgressIndicator()),
                  ],
                ));
        return ColoredBox(
          color: theme.background,
          child: SettledKeyboardInset(
            builder: (context, raw, settled) {
              // Nav-bar inset (not fullscreen) is the floor of both.
              final floor = MediaQuery.paddingOf(context).bottom;
              final rawInset = raw > floor ? raw : floor;
              final settledInset = settled > floor ? settled : floor;
              return Padding(
              // The Scaffold does not resize: the bar rides the live inset,
              // the terminal is laid out once per keyboard open/close.
              padding: EdgeInsets.only(bottom: rawInset),
              child: Column(
            children: [
              if (dropped && s.reconnect.active)
                Material(
                  key: const Key('reconnectingBanner'),
                  color: terminalStatusBannerBackgroundColor(colorScheme),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: terminalStatusBannerForegroundColor(
                              colorScheme,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Reconnecting… (attempt ${s.reconnect.attempt})',
                          style: TextStyle(
                            fontSize: 12,
                            color: terminalStatusBannerForegroundColor(
                              colorScheme,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (dropped)
                Material(
                  key: const Key('reconnectBanner'),
                  color: terminalStatusBannerBackgroundColor(colorScheme),
                  child: InkWell(
                    onTap: widget.onReconnect,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.reconnect.phase == ReconnectPhase.gaveUp
                                  ? 'Disconnected — Tap to reconnect'
                                  : s.lastError ?? 'Connection lost',
                              style: TextStyle(
                                color: terminalStatusBannerForegroundColor(
                                  colorScheme,
                                ),
                              ),
                            ),
                          ),
                          TextButton(
                            key: const Key('reconnectButton'),
                            onPressed: widget.onReconnect,
                            child: const Text('Reconnect'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, cons) {
                    final h = (cons.maxHeight + rawInset - settledInset)
                        .clamp(0.0, double.infinity);
                    return ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: h,
                        maxHeight: h,
                        child: body,
                      ),
                    );
                  },
                ),
              ),
              if (!connecting)
                ListenableBuilder(
                  listenable: AppPreferences.instance,
                  builder: (context, _) => _KeyboardUp(
                   builder: (context, keyboardUp) {
                    final mode = AppPreferences.instance.extraKeysBar;
                    final show = switch (mode) {
                      'always' => true,
                      'never' => false,
                      _ => keyboardUp,
                    };
                    // No animation of its own: the bar follows the keyboard
                    // inset in the same frame, so nothing lags behind it.
                    if (!show) return const SizedBox.shrink();
                    return TerminalExtraKeysBar(
                  ctrl: _ctrl.state,
                  alt: _alt.state,
                  onKey: _sendSpecialKey,
                  onText: _sendShortcutText,
                  onToggleCtrl: _tapCtrl,
                  onToggleAlt: _tapAlt,
                  onFocusKeyboard: _focusKeyboard,
                  onToggleKeyboard: _toggleKeyboard,
                    );
                   },
                  ),
                ),
            ],
          ),
          );
          },
          ),
        );
      },
    );
  }
}

/// Tells whether the soft keyboard is up. The Scaffold above the pane strips
/// the bottom inset from MediaQuery, so this reads the raw view insets.
class _KeyboardUp extends StatefulWidget {
  const _KeyboardUp({required this.builder});
  final Widget Function(BuildContext context, bool up) builder;

  @override
  State<_KeyboardUp> createState() => _KeyboardUpState();
}

class _KeyboardUpState extends State<_KeyboardUp> with WidgetsBindingObserver {
  bool _up = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _up = View.of(context).viewInsets.bottom > 0;
  }

  @override
  void didChangeMetrics() {
    final up = View.of(context).viewInsets.bottom > 0;
    if (up != _up && mounted) setState(() => _up = up);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _up);
}

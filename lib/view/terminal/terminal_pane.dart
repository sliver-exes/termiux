import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/terminal/pinch_zoom.dart';
import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/terminal/extra_keys_bar.dart';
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
    unawaited(_loadPrefs());
  }

  @override
  void dispose() {
    if (s.inputFilter == _applyArmedModifiers) s.inputFilter = null;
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
  }

  // Soft-keyboard text and hardware keys: a single typed character picks up
  // the armed Ctrl/Alt of the extra-keys row.
  String _applyArmedModifiers(String data) {
    if (data.runes.length == 1 && (_ctrl.active || _alt.active)) {
      final ctrl = _ctrl.consume();
      final alt = _alt.consume();
      if (mounted) setState(() {});
      return applyModifiersToText(data, ctrl: ctrl, alt: alt);
    }
    return data;
  }

  void _sendInput(String data) {
    if (_inputEnabled) {
      s.shell?.write(Uint8List.fromList(utf8.encode(data)));
    }
  }

  void _sendSpecialKey(TerminalSpecialKey key) {
    if (!_inputEnabled) return;
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _sendInput(
      specialKeySequence(
        key,
        ctrl: ctrl,
        alt: alt,
        applicationCursor: s.terminal.cursorKeysMode,
      ),
    );
    _focusKeyboard(clearSelection: false);
  }

  void _sendShortcutText(String text) {
    if (!_inputEnabled) return;
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _sendInput(applyModifiersToText(text, ctrl: ctrl, alt: alt));
    _focusKeyboard(clearSelection: false);
  }

  void _tapCtrl() {
    if (_inputEnabled) {
      setState(_ctrl.tap);
      _focusKeyboard(clearSelection: false);
    }
  }

  void _tapAlt() {
    if (_inputEnabled) {
      setState(_alt.tap);
      _focusKeyboard(clearSelection: false);
    }
  }

  void _focusKeyboard({bool clearSelection = true}) {
    if (!_inputEnabled) return;
    if (clearSelection) _controller.clearSelection();
    _viewKey.currentState?.requestKeyboard();
  }

  void _hideKeyboard() {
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
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final connecting = s.status == SessionStatus.connecting;
        final dropped = s.status == SessionStatus.dropped;
        return ColoredBox(
          color: theme.background,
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
                child: Stack(
                  children: [
                    IgnorePointer(
                      ignoring: connecting,
                      child: RepaintBoundary(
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
                ),
              ),
              if (!connecting)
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
        );
      },
    );
  }
}

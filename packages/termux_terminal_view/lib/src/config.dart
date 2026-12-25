import 'package:flutter/foundation.dart';

/// Special keys, encoded by Termux's `KeyHandler` (so application-cursor mode,
/// modifiers and the xterm variants are right).
enum TermuxKey {
  escape,
  tab,
  enter,
  backspace,
  delete,
  insert,
  arrowUp,
  arrowDown,
  arrowLeft,
  arrowRight,
  home,
  end,
  pageUp,
  pageDown,
  f1,
  f2,
  f3,
  f4,
  f5,
  f6,
  f7,
  f8,
  f9,
  f10,
  f11,
  f12,
}

/// Cursor shape. The index matches Termux's `TERMINAL_CURSOR_STYLE_*`.
enum TermuxCursorStyle { block, underline, bar }

/// What the bell character (BEL) does. Termux's default is [vibrate].
enum TermuxBell { none, vibrate, visual }

/// State of a sticky modifier (Ctrl/Alt). Matches Termux's one-shot/lock
/// behaviour: [once] is consumed by the next key, [locked] stays.
enum TermuxModifier { off, once, locked }

/// Which sticky modifier.
enum TermuxModifierKey { ctrl, alt }

/// Terminal colours as ARGB ints (0xAARRGGBB, alpha 0xFF).
@immutable
class TermuxTerminalColors {
  const TermuxTerminalColors({
    required this.foreground,
    required this.background,
    required this.cursor,
    required this.palette,
  }) : assert(palette.length == 16);

  final int foreground;
  final int background;
  final int cursor;

  /// The 16 ANSI colours: black, red, green, yellow, blue, magenta, cyan,
  /// white, then the bright variants.
  final List<int> palette;

  Map<String, Object?> toMap() => {
    'foreground': foreground,
    'background': background,
    'cursor': cursor,
    'palette': palette,
  };

  @override
  bool operator ==(Object other) =>
      other is TermuxTerminalColors &&
      other.foreground == foreground &&
      other.background == background &&
      other.cursor == cursor &&
      listEquals(other.palette, palette);

  @override
  int get hashCode =>
      Object.hash(foreground, background, cursor, Object.hashAll(palette));
}

/// Everything the native view is configured with. Immutable; the controller
/// sends only what changed.
@immutable
class TermuxTerminalConfig {
  const TermuxTerminalConfig({
    this.fontSize = 13,
    this.typefaceAsset,
    this.colors,
    this.cursorStyle = TermuxCursorStyle.block,
    this.cursorBlinkRate = 0,
    this.boldAsBright = true,
    this.bell = TermuxBell.vibrate,
    this.scrollback = 5000,
    this.charBasedInput = true,
    this.allowRemoteClipboard = true,
  });

  /// Font size in logical pixels (dp).
  final double fontSize;

  /// Flutter asset key of a .ttf, for example `assets/fonts/UbuntuMono-Regular.ttf`.
  final String? typefaceAsset;
  final TermuxTerminalColors? colors;
  final TermuxCursorStyle cursorStyle;

  /// Blink interval in ms (100-2000); 0 = no blinking (Termux's default).
  final int cursorBlinkRate;
  final bool boldAsBright;
  final TermuxBell bell;

  /// Scrollback lines. Read once, when the native view is created.
  final int scrollback;

  /// Soft-keyboard mode. true = char-based input (Termux's
  /// `enforce-char-based-input`), which works with Samsung and other IMEs that
  /// misbehave on TYPE_NULL; false = Termux's default TYPE_NULL.
  final bool charBasedInput;

  /// Whether the remote side may write the clipboard (OSC 52, used by tmux and
  /// vim yanks). The selection Copy action is not affected.
  final bool allowRemoteClipboard;

  TermuxTerminalConfig copyWith({
    double? fontSize,
    String? typefaceAsset,
    TermuxTerminalColors? colors,
    TermuxCursorStyle? cursorStyle,
    int? cursorBlinkRate,
    bool? boldAsBright,
    TermuxBell? bell,
    int? scrollback,
    bool? charBasedInput,
    bool? allowRemoteClipboard,
  }) => TermuxTerminalConfig(
    fontSize: fontSize ?? this.fontSize,
    typefaceAsset: typefaceAsset ?? this.typefaceAsset,
    colors: colors ?? this.colors,
    cursorStyle: cursorStyle ?? this.cursorStyle,
    cursorBlinkRate: cursorBlinkRate ?? this.cursorBlinkRate,
    boldAsBright: boldAsBright ?? this.boldAsBright,
    bell: bell ?? this.bell,
    scrollback: scrollback ?? this.scrollback,
    charBasedInput: charBasedInput ?? this.charBasedInput,
    allowRemoteClipboard: allowRemoteClipboard ?? this.allowRemoteClipboard,
  );

  /// Full map, used as the platform view's creation params.
  Map<String, Object?> toMap() => {
    'fontSize': fontSize,
    if (typefaceAsset != null) 'typeface': typefaceAsset,
    if (colors != null) 'colors': colors!.toMap(),
    'cursorStyle': cursorStyle.index,
    'cursorBlinkRate': cursorBlinkRate,
    'boldAsBright': boldAsBright,
    'bell': bell.index,
    'scrollback': scrollback,
    'charBasedInput': charBasedInput,
    'allowOsc52': allowRemoteClipboard,
  };

  /// Only the entries that differ from [old] (what `configure` sends).
  Map<String, Object?> diffFrom(TermuxTerminalConfig old) {
    return {
      if (fontSize != old.fontSize) 'fontSize': fontSize,
      if (typefaceAsset != null && typefaceAsset != old.typefaceAsset)
        'typeface': typefaceAsset,
      if (colors != null && colors != old.colors) 'colors': colors!.toMap(),
      if (cursorStyle != old.cursorStyle) 'cursorStyle': cursorStyle.index,
      if (cursorBlinkRate != old.cursorBlinkRate)
        'cursorBlinkRate': cursorBlinkRate,
      if (boldAsBright != old.boldAsBright) 'boldAsBright': boldAsBright,
      if (bell != old.bell) 'bell': bell.index,
      if (charBasedInput != old.charBasedInput)
        'charBasedInput': charBasedInput,
      if (allowRemoteClipboard != old.allowRemoteClipboard)
        'allowOsc52': allowRemoteClipboard,
    };
  }
}

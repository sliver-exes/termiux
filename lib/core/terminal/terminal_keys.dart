import 'dart:convert';

/// Special keys of the extra-keys row.
enum TerminalSpecialKey {
  escape,
  tab,
  arrowUp,
  arrowDown,
  arrowRight,
  arrowLeft,
  home,
  end,
  pageUp,
  pageDown,
}

/// Framing of termproxy input: `0:<UTF-8 byte length>:<data>`. The length is
/// in bytes, not UTF-16 code units, so multi-byte text stays intact.
String terminalInputFrame(String data) => '0:${utf8.encode(data).length}:$data';

/// The control byte for [char] with Ctrl held, or null when there is none.
/// a-z (and A-Z) give 0x01-0x1a; `[ \ ] ^ _` give 0x1b-0x1f; `@` and space
/// give 0; `?` gives DEL.
int? controlByte(int char) {
  if (char >= 0x61 && char <= 0x7a) {
    return char - 0x60;
  }
  if (char >= 0x41 && char <= 0x5a) {
    return char - 0x40;
  }
  if (char >= 0x5b && char <= 0x5f) {
    return char - 0x40;
  }
  if (char == 0x40 || char == 0x20) {
    return 0;
  }
  if (char == 0x3f) {
    return 0x7f;
  }
  return null;
}

/// Applies Ctrl and Alt to one typed character: Ctrl turns it into its
/// control byte, Alt prefixes ESC. Anything longer than one character, or
/// without a Ctrl mapping, is passed through (with the Alt prefix if any).
String applyModifiersToText(
  String text, {
  bool ctrl = false,
  bool alt = false,
}) {
  if (!ctrl && !alt) {
    return text;
  }
  final runes = text.runes.toList();
  var out = text;
  if (ctrl && runes.length == 1) {
    final byte = controlByte(runes.single);
    if (byte != null) {
      out = String.fromCharCode(byte);
    }
  }
  return alt ? '\x1b$out' : out;
}

/// Bytes for a special key. [applicationCursor] is DECCKM (`ESC [ ? 1 h`).
/// With Ctrl or Alt the xterm modifier form is used (`ESC [ 1 ; m X`).
String specialKeySequence(
  TerminalSpecialKey key, {
  bool ctrl = false,
  bool alt = false,
  bool applicationCursor = false,
}) {
  final modifier = 1 + (alt ? 2 : 0) + (ctrl ? 4 : 0);
  final modified = modifier > 1;

  String cursor(String letter) {
    if (modified) {
      return '\x1b[1;$modifier$letter';
    }
    return applicationCursor ? '\x1bO$letter' : '\x1b[$letter';
  }

  String tilde(int code) => modified ? '\x1b[$code;$modifier~' : '\x1b[$code~';

  return switch (key) {
    TerminalSpecialKey.escape => alt ? '\x1b\x1b' : '\x1b',
    TerminalSpecialKey.tab => alt ? '\x1b\t' : '\t',
    TerminalSpecialKey.arrowUp => cursor('A'),
    TerminalSpecialKey.arrowDown => cursor('B'),
    TerminalSpecialKey.arrowRight => cursor('C'),
    TerminalSpecialKey.arrowLeft => cursor('D'),
    TerminalSpecialKey.home => cursor('H'),
    TerminalSpecialKey.end => cursor('F'),
    TerminalSpecialKey.pageUp => tilde(5),
    TerminalSpecialKey.pageDown => tilde(6),
  };
}

enum StickyState { off, once, locked }

/// A Ctrl or Alt key of the extra-keys row. One tap arms it for the next key
/// only; a second tap soon after locks it; tapping an armed or locked key
/// turns it off.
class StickyModifier {
  StickyModifier({
    this.doubleTapWindow = const Duration(milliseconds: 400),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration doubleTapWindow;
  final DateTime Function() _clock;

  StickyState state = StickyState.off;
  DateTime? _lastTap;

  bool get active => state != StickyState.off;

  void tap() {
    final now = _clock();
    final last = _lastTap;
    _lastTap = now;
    switch (state) {
      case StickyState.off:
        state = StickyState.once;
      case StickyState.once:
        state = last != null && now.difference(last) <= doubleTapWindow
            ? StickyState.locked
            : StickyState.off;
      case StickyState.locked:
        state = StickyState.off;
    }
  }

  /// Returns whether the modifier applies to the key being sent now, and
  /// disarms a one-shot modifier. A locked modifier stays on.
  bool consume() {
    final applies = active;
    if (state == StickyState.once) {
      state = StickyState.off;
    }
    return applies;
  }
}

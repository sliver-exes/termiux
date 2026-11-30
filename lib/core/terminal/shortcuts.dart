import 'package:flutter/services.dart';

enum ShortcutAction { newTab, selectTab, copy, paste }

/// A matched hardware-keyboard shortcut. [index] is the zero-based tab for
/// [ShortcutAction.selectTab].
class ShortcutHit {
  const ShortcutHit(this.action, [this.index = 0]);

  final ShortcutAction action;
  final int index;
}

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// Ctrl+Shift+C/V copy and paste, Ctrl+Shift+T new tab, Alt+1..9 select tab.
/// Pure: the caller passes the modifier state.
ShortcutHit? terminalShortcutFor(
  LogicalKeyboardKey key, {
  required bool ctrl,
  required bool shift,
  required bool alt,
}) {
  if (ctrl && shift && !alt) {
    if (key == LogicalKeyboardKey.keyC) {
      return const ShortcutHit(ShortcutAction.copy);
    }
    if (key == LogicalKeyboardKey.keyV) {
      return const ShortcutHit(ShortcutAction.paste);
    }
    if (key == LogicalKeyboardKey.keyT) {
      return const ShortcutHit(ShortcutAction.newTab);
    }
  }
  if (alt && !ctrl && !shift) {
    final i = _digits.indexOf(key);
    if (i >= 0) return ShortcutHit(ShortcutAction.selectTab, i);
  }
  return null;
}

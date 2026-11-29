import 'package:flutter/material.dart';

import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termiux/view/terminal_visuals.dart';

// Reused verbatim from PVE Manager (MIT, Copyright (c) 2026 Canary233),
// lib/view/local_terminal_screen.dart. The bar below must stay
// byte-identical to that source; do not restyle it.

/// The original two-row shortcut bar. Ctrl and Alt are sticky for the next
/// key, from this bar or the soft keyboard.
class TerminalExtraKeysBar extends StatelessWidget {
  const TerminalExtraKeysBar({
    super.key,
    required this.ctrl,
    required this.alt,
    required this.onKey,
    required this.onText,
    required this.onToggleCtrl,
    required this.onToggleAlt,
    required this.onFocusKeyboard,
    required this.onToggleKeyboard,
  });

  final StickyState ctrl;
  final StickyState alt;
  final ValueChanged<TerminalSpecialKey> onKey;
  final ValueChanged<String> onText;
  final VoidCallback onToggleCtrl;
  final VoidCallback onToggleAlt;
  final VoidCallback onFocusKeyboard;
  final VoidCallback onToggleKeyboard;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    Widget key(String label, TerminalSpecialKey k) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          onPressed: () => onKey(k),
        );
    Widget text(String label) => TerminalShortcutTile.button(
      key: Key('extraKey_$label'),
      label: label,
      onPressed: () => onText(label),
    );
    Widget sticky(String label, StickyState state, VoidCallback onTap) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          active: state != StickyState.off,
          onPressed: onTap,
        );

    return ColoredBox(
      color: terminalShortcutBarBackgroundColor(colorScheme),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TerminalShortcutRow(
              children: [
                key('ESC', TerminalSpecialKey.escape),
                text('/'),
                text('|'),
                key('HOME', TerminalSpecialKey.home),
                key('↑', TerminalSpecialKey.arrowUp),
                key('END', TerminalSpecialKey.end),
                key('PGUP', TerminalSpecialKey.pageUp),
                TerminalShortcutTile.button(
                  label: 'FN',
                  onPressed: onFocusKeyboard,
                ),
              ],
            ),
            _TerminalShortcutRow(
              children: [
                key('TAB', TerminalSpecialKey.tab),
                sticky('CTRL', ctrl, onToggleCtrl),
                sticky('ALT', alt, onToggleAlt),
                key('←', TerminalSpecialKey.arrowLeft),
                key('↓', TerminalSpecialKey.arrowDown),
                key('→', TerminalSpecialKey.arrowRight),
                key('PGDN', TerminalSpecialKey.pageDown),
                TerminalShortcutTile.icon(
                  icon: Icons.keyboard_alt_rounded,
                  onPressed: onToggleKeyboard,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TerminalShortcutRow extends StatelessWidget {
  const _TerminalShortcutRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: terminalShortcutCellExtent,
      child: Row(
        children: [for (final child in children) Expanded(child: child)],
      ),
    );
  }
}

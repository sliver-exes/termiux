import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:termiux/core/settings/terminal_font.dart';
import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';
import 'package:xterm/xterm.dart' show TerminalTheme;

/// Android uses Termux's own terminal view (packages/termux_terminal_view);
/// every other platform keeps xterm.dart.
bool get useTermuxTerminalView => !kIsWeb && Platform.isAndroid;

/// Flutter asset key of [font]'s regular face, or null for the system
/// monospace font (Termux then uses Typeface.MONOSPACE).
String? termuxTypefaceAsset(TerminalFont font) => switch (font) {
  TerminalFont.ubuntuMono => 'assets/fonts/UbuntuMono-Regular.ttf',
  TerminalFont.jetBrainsMono => 'assets/fonts/JetBrainsMono-Regular.ttf',
  TerminalFont.firaCode => 'assets/fonts/FiraCode-Regular.ttf',
  TerminalFont.sourceCodePro => 'assets/fonts/SourceCodePro-Regular.ttf',
  TerminalFont.system => null,
};

/// Maps an xterm theme (our black default with the Tango palette) onto
/// Termux's colour scheme.
TermuxTerminalColors termuxColorsFromTheme(TerminalTheme t) =>
    TermuxTerminalColors(
      foreground: t.foreground.toARGB32(),
      background: t.background.toARGB32(),
      cursor: t.cursor.toARGB32(),
      palette: [
        for (final c in [
          t.black,
          t.red,
          t.green,
          t.yellow,
          t.blue,
          t.magenta,
          t.cyan,
          t.white,
          t.brightBlack,
          t.brightRed,
          t.brightGreen,
          t.brightYellow,
          t.brightBlue,
          t.brightMagenta,
          t.brightCyan,
          t.brightWhite,
        ])
          c.toARGB32(),
      ],
    );

/// Snackbar text shown each time a server writes the clipboard (OSC 52).
String remoteCopyNotice(String host) => 'Copied from $host';

TermuxKey termuxKeyFor(TerminalSpecialKey key) =>
    TermuxKey.values.byName(key.name);

TermuxModifier termuxModifierFor(StickyState state) =>
    TermuxModifier.values[state.index];

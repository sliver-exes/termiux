import 'dart:async';

import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

const double terminalShortcutCellExtent = 42;
const double terminalShortcutIconSize = 18;

const TextStyle terminalShortcutLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w700,
  letterSpacing: 0,
  height: 1.0,
);

Color terminalScreenBackgroundColor(ColorScheme colorScheme) {
  return colorScheme.surfaceContainerLow;
}

Color terminalConsoleBackgroundColor(ColorScheme colorScheme) {
  return colorScheme.surfaceContainerLowest;
}

Color terminalShortcutBarBackgroundColor(ColorScheme colorScheme) {
  return colorScheme.surfaceContainerLow;
}

Color terminalShortcutTileForegroundColor(
  ColorScheme colorScheme, {
  required bool active,
}) {
  return active ? colorScheme.onPrimaryContainer : colorScheme.onSurfaceVariant;
}

Color terminalStatusBannerBackgroundColor(ColorScheme colorScheme) {
  return colorScheme.surfaceContainerHighest;
}

Color terminalStatusBannerForegroundColor(ColorScheme colorScheme) {
  return colorScheme.onSurface;
}

String terminalBackgroundCssColor(ColorScheme colorScheme) {
  return _toCssColor(terminalConsoleBackgroundColor(colorScheme));
}

/// Follows the app colour scheme (the original behaviour).
TerminalTheme buildAppTerminalTheme(ColorScheme colorScheme) {
  final background = terminalConsoleBackgroundColor(colorScheme);
  final foreground = colorScheme.onSurface;

  return TerminalTheme(
    cursor: colorScheme.primary,
    selection: colorScheme.primary.withValues(alpha: 0.24),
    foreground: foreground,
    background: background,
    black: const Color(0xff141210),
    red: const Color(0xffe06c75),
    green: const Color(0xff98c379),
    yellow: const Color(0xffd19a66),
    blue: const Color(0xff61afef),
    magenta: const Color(0xffc678dd),
    cyan: const Color(0xff56b6c2),
    white: foreground,
    brightBlack: Color.alphaBlend(
      colorScheme.onSurface.withValues(alpha: 0.4),
      background,
    ),
    brightRed: const Color(0xffef7f8a),
    brightGreen: const Color(0xffb7d98a),
    brightYellow: const Color(0xffe5c07b),
    brightBlue: const Color(0xff89b4fa),
    brightMagenta: const Color(0xffd7a7eb),
    brightCyan: const Color(0xff7bd0d9),
    brightWhite: colorScheme.onSurface,
    searchHitBackground: colorScheme.tertiaryContainer,
    searchHitBackgroundCurrent: colorScheme.primaryContainer,
    searchHitForeground: colorScheme.onPrimaryContainer,
  );
}

/// Selectable terminal palettes.
enum TerminalThemeChoice {
  terminalBlack,
  ubuntu,
  dark,
  app;

  static TerminalThemeChoice fromName(String? name) => values.firstWhere(
    (v) => v.name == name,
    orElse: () => TerminalThemeChoice.terminalBlack,
  );
}

// Tango ANSI colours, as used by the Ubuntu terminal.
const _tangoNormal = <Color>[
  Color(0xFF2E3436),
  Color(0xFFCC0000),
  Color(0xFF4E9A06),
  Color(0xFFC4A000),
  Color(0xFF3465A4),
  Color(0xFF75507B),
  Color(0xFF06989A),
  Color(0xFFD3D7CF),
];
const _tangoBright = <Color>[
  Color(0xFF555753),
  Color(0xFFEF2929),
  Color(0xFF8AE234),
  Color(0xFFFCE94F),
  Color(0xFF729FCF),
  Color(0xFFAD7FA8),
  Color(0xFF34E2E2),
  Color(0xFFEEEEEC),
];

TerminalTheme _tangoTheme({
  required Color background,
  required Color foreground,
  required Color cursor,
  required ColorScheme colorScheme,
}) {
  return TerminalTheme(
    cursor: cursor,
    selection: const Color(0x4DFFFFFF),
    foreground: foreground,
    background: background,
    black: _tangoNormal[0],
    red: _tangoNormal[1],
    green: _tangoNormal[2],
    yellow: _tangoNormal[3],
    blue: _tangoNormal[4],
    magenta: _tangoNormal[5],
    cyan: _tangoNormal[6],
    white: _tangoNormal[7],
    brightBlack: _tangoBright[0],
    brightRed: _tangoBright[1],
    brightGreen: _tangoBright[2],
    brightYellow: _tangoBright[3],
    brightBlue: _tangoBright[4],
    brightMagenta: _tangoBright[5],
    brightCyan: _tangoBright[6],
    brightWhite: _tangoBright[7],
    searchHitBackground: colorScheme.tertiaryContainer,
    searchHitBackgroundCurrent: colorScheme.primaryContainer,
    searchHitForeground: colorScheme.onPrimaryContainer,
  );
}

const terminalBlackBackground = Color(0xFF000000);
const terminalBlackForeground = Color(0xFFD3D7CF);
const ubuntuTerminalBackground = Color(0xFF300A24);
const darkTerminalBackground = Color(0xFF000000);
const darkTerminalForeground = Color(0xFFD3D7CF);

TerminalTheme buildTerminalThemeFor(
  TerminalThemeChoice choice,
  ColorScheme colorScheme,
) {
  return switch (choice) {
    TerminalThemeChoice.terminalBlack => _tangoTheme(
      background: terminalBlackBackground,
      foreground: terminalBlackForeground,
      cursor: terminalBlackForeground,
      colorScheme: colorScheme,
    ),
    TerminalThemeChoice.ubuntu => _tangoTheme(
      background: ubuntuTerminalBackground,
      foreground: const Color(0xFFFFFFFF),
      cursor: const Color(0xFFFFFFFF),
      colorScheme: colorScheme,
    ),
    TerminalThemeChoice.dark => _tangoTheme(
      background: darkTerminalBackground,
      foreground: darkTerminalForeground,
      cursor: darkTerminalForeground,
      colorScheme: colorScheme,
    ),
    TerminalThemeChoice.app => buildAppTerminalTheme(colorScheme),
  };
}

String _toCssColor(Color color) {
  int component(double value) => (value * 255).round().clamp(0, 255).toInt();

  final r = component(color.r);
  final g = component(color.g);
  final b = component(color.b);
  final a = color.a;
  if (a >= 0.999) {
    return '#${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}';
  }
  return 'rgba($r, $g, $b, ${a.toStringAsFixed(3)})';
}

/// Keys that repeat while held, as in Termux's extra-keys row (arrows and
/// paging; not Ctrl/Alt/Tab/Esc).
const Set<String> kTerminalRepeatLabels = {'↑', '↓', '←', '→', 'PGUP', 'PGDN'};

/// Termux ExtraKeysView: first repeat after 400 ms, then every 80 ms.
const Duration kTerminalRepeatDelay = Duration(milliseconds: 400);
const Duration kTerminalRepeatInterval = Duration(milliseconds: 80);

class TerminalShortcutTile extends StatefulWidget {
  const TerminalShortcutTile.button({
    super.key,
    required this.label,
    required this.onPressed,
    this.active = false,
  }) : icon = null;

  const TerminalShortcutTile.icon({
    super.key,
    required this.icon,
    required this.onPressed,
  }) : label = null,
       active = false;

  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool active;

  @override
  State<TerminalShortcutTile> createState() => _TerminalShortcutTileState();
}

class _TerminalShortcutTileState extends State<TerminalShortcutTile> {
  Timer? _repeatTimer;
  bool _repeated = false;

  bool get _repeats =>
      widget.label != null && kTerminalRepeatLabels.contains(widget.label);

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _down(TapDownDetails _) {
    _repeated = false;
    if (!_repeats || widget.onPressed == null) {
      return;
    }
    _stopRepeat();
    _repeatTimer = Timer(kTerminalRepeatDelay, () {
      _repeated = true;
      widget.onPressed?.call();
      _repeatTimer = Timer.periodic(kTerminalRepeatInterval, (_) {
        widget.onPressed?.call();
      });
    });
  }

  void _tap() {
    _stopRepeat();
    if (!_repeated) {
      widget.onPressed?.call();
    }
    _repeated = false;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = widget.active
        ? colorScheme.primary
        : terminalShortcutTileForegroundColor(
            colorScheme,
            active: widget.active,
          );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onPressed == null ? null : _tap,
        onTapDown: _down,
        onTapCancel: _stopRepeat,
        child: Center(
          child: widget.icon != null
              ? Icon(
                  widget.icon,
                  size: terminalShortcutIconSize,
                  color: foreground,
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.label!,
                    style: terminalShortcutLabelStyle.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/view/terminal_visuals.dart';
import 'package:xterm/src/ui/painter.dart';
import 'package:xterm/xterm.dart';

/// Covers the vendored xterm patch (packages/xterm, see NOTICE.md).
void main() {
  final theme = buildTerminalThemeFor(
    TerminalThemeChoice.terminalBlack,
    const ColorScheme.dark(),
  );

  TerminalPainter painter({required bool boldAsBright}) => TerminalPainter(
    theme: theme,
    textStyle: const TerminalStyle(),
    textScaler: TextScaler.noScaling,
    boldAsBright: boldAsBright,
  );

  // Named colour 2 (green), as `ESC[32m` stores it.
  const green = CellColor.named | 2;

  test('bold + colour 2 draws bright green #8AE234', () {
    expect(
      painter(boldAsBright: true).resolveForegroundColor(green, bold: true),
      const Color(0xFF8AE234),
    );
  });

  test('non-bold colour 2 stays #4E9A06', () {
    expect(
      painter(boldAsBright: true).resolveForegroundColor(green),
      const Color(0xFF4E9A06),
    );
  });

  test('bold + colour 4 draws bright blue #729FCF', () {
    expect(
      painter(
        boldAsBright: true,
      ).resolveForegroundColor(CellColor.named | 4, bold: true),
      const Color(0xFF729FCF),
    );
  });

  test('option off: bold keeps the normal colour', () {
    expect(
      painter(boldAsBright: false).resolveForegroundColor(green, bold: true),
      const Color(0xFF4E9A06),
    );
  });

  test('already bright, 256-palette >7 and RGB colours are not shifted', () {
    final p = painter(boldAsBright: true);
    expect(
      p.resolveForegroundColor(CellColor.named | 10, bold: true),
      const Color(0xFF8AE234),
    );
    expect(
      p.resolveForegroundColor(CellColor.rgb | 0x112233, bold: true),
      const Color(0xFF112233),
    );
    expect(
      p.resolveForegroundColor(CellColor.normal, bold: true),
      theme.foreground,
    );
  });
}

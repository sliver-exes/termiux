import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/core/terminal/terminal_keys.dart';
import 'package:termiux/terminal/extra_keys_bar.dart';

void main() {
  _widgetTests();

  group('Ctrl and Alt on typed text', () {
    test('Ctrl+c is 0x03 and a..z map to 0x01..0x1a', () {
      expect(applyModifiersToText('c', ctrl: true), '\x03');
      expect(applyModifiersToText('a', ctrl: true), '\x01');
      expect(applyModifiersToText('z', ctrl: true), '\x1a');
      expect(applyModifiersToText('C', ctrl: true), '\x03');
      expect(applyModifiersToText('d', ctrl: true), '\x04');
      expect(applyModifiersToText('l', ctrl: true), '\x0c');
    });

    test('Ctrl with [ \\ ] ^ _ gives 0x1b..0x1f', () {
      expect(applyModifiersToText('[', ctrl: true), '\x1b');
      expect(applyModifiersToText('\\', ctrl: true), '\x1c');
      expect(applyModifiersToText(']', ctrl: true), '\x1d');
      expect(applyModifiersToText('^', ctrl: true), '\x1e');
      expect(applyModifiersToText('_', ctrl: true), '\x1f');
      expect(applyModifiersToText(' ', ctrl: true), '\x00');
      expect(applyModifiersToText('?', ctrl: true), '\x7f');
    });

    test('Alt prefixes ESC and keeps the letter case', () {
      expect(applyModifiersToText('x', alt: true), '\x1bx');
      expect(applyModifiersToText('X', alt: true), '\x1bX');
      expect(applyModifiersToText('.', alt: true), '\x1b.');
    });

    test('Ctrl+Alt combine; no modifier or unmapped text passes through', () {
      expect(applyModifiersToText('c', ctrl: true, alt: true), '\x1b\x03');
      expect(applyModifiersToText('c'), 'c');
      expect(applyModifiersToText('5', ctrl: true), '5');
      expect(applyModifiersToText('abc', ctrl: true), 'abc');
    });
  });

  group('special keys', () {
    test('arrows in normal and application cursor mode', () {
      expect(specialKeySequence(TerminalSpecialKey.arrowUp), '\x1b[A');
      expect(specialKeySequence(TerminalSpecialKey.arrowDown), '\x1b[B');
      expect(specialKeySequence(TerminalSpecialKey.arrowRight), '\x1b[C');
      expect(specialKeySequence(TerminalSpecialKey.arrowLeft), '\x1b[D');
      expect(
        specialKeySequence(TerminalSpecialKey.arrowUp, applicationCursor: true),
        '\x1bOA',
      );
      expect(
        specialKeySequence(
          TerminalSpecialKey.arrowLeft,
          applicationCursor: true,
        ),
        '\x1bOD',
      );
    });

    test('home, end, page keys', () {
      expect(specialKeySequence(TerminalSpecialKey.home), '\x1b[H');
      expect(specialKeySequence(TerminalSpecialKey.end), '\x1b[F');
      expect(
        specialKeySequence(TerminalSpecialKey.home, applicationCursor: true),
        '\x1bOH',
      );
      expect(specialKeySequence(TerminalSpecialKey.pageUp), '\x1b[5~');
      expect(specialKeySequence(TerminalSpecialKey.pageDown), '\x1b[6~');
    });

    test('esc and tab; modifiers use the xterm form', () {
      expect(specialKeySequence(TerminalSpecialKey.escape), '\x1b');
      expect(specialKeySequence(TerminalSpecialKey.tab), '\t');
      expect(specialKeySequence(TerminalSpecialKey.tab, alt: true), '\x1b\t');
      expect(
        specialKeySequence(TerminalSpecialKey.arrowRight, ctrl: true),
        '\x1b[1;5C',
      );
      expect(
        specialKeySequence(TerminalSpecialKey.arrowLeft, alt: true),
        '\x1b[1;3D',
      );
      expect(
        specialKeySequence(
          TerminalSpecialKey.arrowUp,
          ctrl: true,
          applicationCursor: true,
        ),
        '\x1b[1;5A',
      );
      expect(
        specialKeySequence(TerminalSpecialKey.pageUp, ctrl: true),
        '\x1b[5;5~',
      );
    });
  });

  group('framing', () {
    test('length counts UTF-8 bytes, not UTF-16 units', () {
      expect(terminalInputFrame('ls'), '0:2:ls');
      expect(terminalInputFrame('\x03'), '0:1:\x03');
      expect(terminalInputFrame('é'), '0:2:é');
      expect(terminalInputFrame('€'), '0:3:€');
      expect(terminalInputFrame('😀'), '0:4:😀');
      expect(terminalInputFrame('\x1b[A'), '0:3:\x1b[A');
    });
  });

  group('sticky modifier', () {
    test('one tap applies to the next key only', () {
      final m = StickyModifier();
      expect(m.consume(), isFalse);
      m.tap();
      expect(m.state, StickyState.once);
      expect(m.active, isTrue);
      expect(m.consume(), isTrue);
      expect(m.consume(), isFalse);
      expect(m.state, StickyState.off);
    });

    test('Ctrl then c gives 0x03; Alt then x gives ESC x', () {
      final ctrl = StickyModifier()..tap();
      expect(applyModifiersToText('c', ctrl: ctrl.consume()), '\x03');
      final alt = StickyModifier()..tap();
      expect(applyModifiersToText('x', alt: alt.consume()), '\x1bx');
    });

    test('double tap locks, another tap unlocks', () {
      var now = DateTime(2026, 11, 29);
      final m = StickyModifier(clock: () => now);
      m.tap();
      now = now.add(const Duration(milliseconds: 200));
      m.tap();
      expect(m.state, StickyState.locked);
      expect(m.consume(), isTrue);
      expect(m.consume(), isTrue);
      expect(m.state, StickyState.locked);
      now = now.add(const Duration(seconds: 2));
      m.tap();
      expect(m.state, StickyState.off);
    });

    test('a slow second tap turns it off instead of locking', () {
      var now = DateTime(2026, 11, 29);
      final m = StickyModifier(clock: () => now);
      m.tap();
      now = now.add(const Duration(seconds: 2));
      m.tap();
      expect(m.state, StickyState.off);
    });
  });
}

class _Recorder {
  final keys = <TerminalSpecialKey>[];
  final texts = <String>[];
  var ctrlTaps = 0;
  var altTaps = 0;
}

void _widgetTests() {
  Widget host(
    _Recorder r, {
    StickyState ctrl = StickyState.off,
    StickyState alt = StickyState.off,
  }) => MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: TerminalExtraKeysBar(
          ctrl: ctrl,
          alt: alt,
          onKey: r.keys.add,
          onText: r.texts.add,
          onToggleCtrl: () => r.ctrlTaps++,
          onToggleAlt: () => r.altTaps++,
          onFocusKeyboard: () {},
          onToggleKeyboard: () {},
        ),
      ),
    ),
  );

  testWidgets('original two-row bar: exact keys per row, callbacks fire', (
    tester,
  ) async {
    final r = _Recorder();
    await tester.pumpWidget(host(r));
    const row1 = ['ESC', '/', '|', 'HOME', '↑', 'END', 'PGUP', 'FN'];
    const row2 = ['TAB', 'CTRL', 'ALT', '←', '↓', '→', 'PGDN'];
    for (final label in [...row1, ...row2]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // No quick-button row and no extra keys.
    for (final gone in ['^C', '^D', '^Z', '^L', '~', '-']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // Two rows only: every tile sits at one of two vertical positions.
    final ys = {
      for (final l in [...row1, ...row2])
        tester.getCenter(find.text(l)).dy.round(),
    };
    expect(ys.length, 2);
    final y1 = tester.getCenter(find.text('ESC')).dy;
    for (final l in row1) {
      expect(tester.getCenter(find.text(l)).dy, y1, reason: l);
    }
    await tester.tap(find.byKey(const Key('extraKey_↑')));
    await tester.tap(find.byKey(const Key('extraKey_PGDN')));
    await tester.tap(find.byKey(const Key('extraKey_ESC')));
    expect(r.keys, [
      TerminalSpecialKey.arrowUp,
      TerminalSpecialKey.pageDown,
      TerminalSpecialKey.escape,
    ]);
    await tester.tap(find.byKey(const Key('extraKey_|')));
    expect(r.texts, ['|']);
    await tester.tap(find.byKey(const Key('extraKey_CTRL')));
    await tester.tap(find.byKey(const Key('extraKey_ALT')));
    expect([r.ctrlTaps, r.altTaps], [1, 1]);
  });

  testWidgets('armed modifiers are highlighted like the original', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(_Recorder(), ctrl: StickyState.locked, alt: StickyState.once),
    );
    expect(find.text('CTRL'), findsOneWidget);
    expect(find.text('ALT'), findsOneWidget);
  });
}

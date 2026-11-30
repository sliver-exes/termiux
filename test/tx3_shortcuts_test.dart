import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/core/terminal/shortcuts.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/terminal/host_picker_sheet.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

void main() {
  test('terminalShortcutFor maps the documented combos only', () {
    ShortcutHit? f(LogicalKeyboardKey k, {bool c = false, bool s = false, bool a = false}) =>
        terminalShortcutFor(k, ctrl: c, shift: s, alt: a);
    expect(f(LogicalKeyboardKey.keyC, c: true, s: true)?.action, ShortcutAction.copy);
    expect(f(LogicalKeyboardKey.keyV, c: true, s: true)?.action, ShortcutAction.paste);
    expect(f(LogicalKeyboardKey.keyT, c: true, s: true)?.action, ShortcutAction.newTab);
    expect(f(LogicalKeyboardKey.digit3, a: true)?.index, 2);
    expect(f(LogicalKeyboardKey.digit3, a: true)?.action, ShortcutAction.selectTab);
    expect(f(LogicalKeyboardKey.keyC, c: true), isNull);
    expect(f(LogicalKeyboardKey.digit1), isNull);
  });

  testWidgets('TX3: Alt+2 selects the second tab, Ctrl+Shift+T opens the picker', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      for (final h in const [
        Host(id: 'h1', label: 'alpha', address: 'a'),
        Host(id: 'h2', label: 'beta', address: 'b'),
      ]) {
        final conn = Ui2Connection(ChmodSftp());
        final s = SessionManager.instance.create(h, SessionKind.terminal);
        s.attach(conn, shellSession: await conn.openShell());
        if (h.id == 'h1') {
          a = s;
        } else {
          b = s;
        }
      }
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    expect(SessionManager.instance.selectedTerminalId, a.id);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await settle(tester);
    expect(SessionManager.instance.selectedTerminalId, b.id);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byType(HostPickerSheet), findsOneWidget);
  });
}

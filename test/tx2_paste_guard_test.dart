import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/terminal/paste_guard.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

void main() {
  test('isRiskyPaste: only multi-char text with a line break', () {
    expect(isRiskyPaste('\r'), isFalse);
    expect(isRiskyPaste('ls'), isFalse);
    expect(isRiskyPaste('a\nb'), isTrue);
    expect(isRiskyPaste('rm x\r'), isTrue);
    expect(isRiskyPaste('\x1b[200~a\nb\x1b[201~'), isFalse);
  });

  test('pasteWithoutEnter joins lines with a space', () {
    expect(pasteWithoutEnter('a\r\nb\nc\n'), 'a b c');
  });

  Future<(AppSession, Ui2Connection)> open(WidgetTester tester) async {
    await buildEnv(tester);
    late AppSession s;
    late Ui2Connection conn;
    await tester.runAsync(() async {
      conn = Ui2Connection(ChmodSftp());
      s = SessionManager.instance.create(
        const Host(id: 'h1', label: 'alpha', address: 'a'),
        SessionKind.terminal,
      );
      s.attach(conn, shellSession: await conn.openShell());
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, s)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    return (s, conn);
  }

  testWidgets('TX2: multi-line paste asks; Paste sends it, Cancel drops it', (
    tester,
  ) async {
    final (s, conn) = await open(tester);
    final shell = conn.shells.single;

    s.terminal.paste('echo 1\necho 2');
    await settle(tester);
    expect(find.byKey(const Key('pasteConfirm')), findsOneWidget);
    expect(shell.writtenText, isEmpty);
    await tester.tap(find.byKey(const Key('pasteCancel')));
    await settle(tester);
    expect(shell.writtenText, isEmpty);

    s.terminal.paste('echo 1\necho 2');
    await settle(tester);
    await tester.tap(find.byKey(const Key('pasteAll')));
    await settle(tester);
    expect(shell.writtenText, 'echo 1\necho 2');

    s.terminal.paste('x\ny');
    await settle(tester);
    await tester.tap(find.byKey(const Key('pasteWithoutEnter')));
    await settle(tester);
    expect(shell.writtenText.endsWith('x y'), isTrue);

    // Single-line paste goes straight through.
    s.terminal.paste('ls');
    await settle(tester);
    expect(find.byKey(const Key('pasteConfirm')), findsNothing);
    expect(shell.writtenText.endsWith('ls'), isTrue);
  });
}

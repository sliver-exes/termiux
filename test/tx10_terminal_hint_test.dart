import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

void main() {
  testWidgets('TX10: the hint shows once and is dismissible', (tester) async {
    await buildEnv(tester);
    late AppSession a;
    await tester.runAsync(() async {
      final conn = Ui2Connection(ChmodSftp());
      a = SessionManager.instance.create(
        const Host(id: 'h1', label: 'alpha', address: 'a'),
        SessionKind.terminal,
      );
      a.attach(conn, shellSession: await conn.openShell());
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    expect(find.byKey(const Key('terminalHint')), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool('terminal_hint_seen'),
      isTrue,
    );

    await tester.tap(find.byKey(const Key('terminalHintDismiss')));
    await tester.pump();
    expect(find.byKey(const Key('terminalHint')), findsNothing);

    // Closing and opening the terminal screen again: not shown a second time.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    expect(find.byKey(const Key('terminalHint')), findsNothing);
  });
}

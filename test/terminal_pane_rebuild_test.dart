// The terminal pane must not rebuild while output streams in: the xterm view
// listens to the terminal itself, and modifier / zoom state lives in leaf
// notifiers.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/terminal/terminal_pane.dart';

import 'support/ui2_support.dart';

void main() {
  testWidgets('200 output chunks cause 0 rebuilds of TerminalPane', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession s;
    await tester.runAsync(() async {
      final conn = Ui2Connection(ChmodSftp());
      s = SessionManager.instance.create(
        const Host(id: 'h', label: 'box', address: 'a'),
        SessionKind.terminal,
      );
      s.attach(conn, shellSession: await conn.openShell());
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TerminalPane(session: s, onReconnect: () {})),
      ),
    );
    await settle(tester, 3);

    var paneBuilds = 0;
    debugOnRebuildDirtyWidget = (e, builtOnce) {
      if (e.widget is TerminalPane) paneBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var i = 0; i < 200; i++) {
      s.terminal.write('output line $i\r\n');
      if (i % 20 == 0) await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 16));
    expect(paneBuilds, 0);
  });
}

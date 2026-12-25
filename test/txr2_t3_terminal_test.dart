// Round 2 terminal + connect fixes: 48 dp tab targets with semantics, the tabs
// screen not rebuilding the pane on manager notifications, back cancelling a
// connect, and quick connect feedback.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/terminal/terminal_pane.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

Future<AppSession> _open(Host host) async {
  final conn = Ui2Connection(ChmodSftp());
  final s = SessionManager.instance.create(host, SessionKind.terminal);
  s.attach(conn, shellSession: await conn.openShell());
  return s;
}

void main() {
  testWidgets('tab strip targets are 48 dp and tabs carry labelled semantics', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession a;
    await tester.runAsync(() async {
      a = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    for (final k in [
      const Key('tabBack'),
      const Key('tabAdd'),
      const Key('terminalMenu'),
      Key('tabClose_${a.id}'),
      Key('tab_${a.id}'),
    ]) {
      final r = tester.getRect(find.byKey(k));
      expect(r.height, greaterThanOrEqualTo(48), reason: '$k height');
      if (k != Key('tab_${a.id}')) {
        expect(r.width, greaterThanOrEqualTo(48), reason: '$k width');
      }
    }
    final handle = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel('${a.title}, connected'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Close ${a.title}'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('manager notifications do not rebuild the terminal pane', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      a = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
      b = await _open(const Host(id: 'h2', label: 'beta', address: 'b'));
    });
    SessionManager.instance.selectTerminal(a);
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    var paneBuilds = 0;
    debugOnRebuildDirtyWidget = (e, builtOnce) {
      if (e.widget is TerminalPane) paneBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    // Same terminal selected again: the manager notifies, the pane stays.
    SessionManager.instance.selectTerminal(a);
    await tester.pump();
    await tester.pump();
    expect(paneBuilds, 0);
    expect(b.id, isNot(a.id));
  });

  testWidgets('system back while prompting cancels the connect', (
    tester,
  ) async {
    await buildEnv(
      tester,
      hosts: [
        const Host(
          label: 'web-1',
          address: '10.0.0.1',
          username: 'root',
          auth: AuthRef.password('secret'),
        ),
      ],
    );
    await tester.pumpWidget(
      launcher((c) => startConnect(c, hostsOut.first)),
    );
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    expect(find.byKey(const Key('hostKeyFirstUse')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byKey(const Key('hostKeyFirstUse')), findsNothing);
    expect(find.byType(ConnectSheet), findsNothing);
    expect(SessionManager.instance.terminals, isEmpty);
  });

  testWidgets('quick connect: error on bad input, clears after a start', (
    tester,
  ) async {
    await buildEnv(tester);
    await tester.pumpWidget(wrap(const Scaffold(body: ConnectionsTab())));
    await tester.pump();

    final field = find.descendant(
      of: find.byKey(const Key('quickConnectBar')),
      matching: find.byType(TextField),
    );
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.byKey(const Key('quickConnectError')), findsOneWidget);

    await tester.enterText(field, 'ssh me@box');
    await tester.pump();
    expect(find.byKey(const Key('quickConnectError')), findsNothing);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(
      tester.widget<TextField>(field).controller!.text,
      isEmpty,
    );
    await settle(tester, 2);
  });
}

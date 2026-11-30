import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

Future<(AppSession, Ui2Connection)> _open(Host host) async {
  final conn = Ui2Connection(ChmodSftp());
  final s = SessionManager.instance.create(host, SessionKind.terminal);
  s.attach(conn, shellSession: await conn.openShell());
  return (s, conn);
}

void main() {
  testWidgets('terminal tabs: open two, switch, close one, close last pops', (
    tester,
  ) async {
    await buildEnv(tester);
    AppPreferences.instance.setExtraKeysBar('always');
    addTearDown(() => AppPreferences.instance.setExtraKeysBar('auto'));
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      a = (await _open(const Host(id: 'h1', label: 'alpha', address: 'a'))).$1;
      b = (await _open(const Host(id: 'h2', label: 'beta', address: 'b'))).$1;
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    expect(find.byType(TerminalTabsScreen), findsOneWidget);
    expect(find.byKey(Key('tab_${a.id}')), findsOneWidget);
    expect(find.byKey(Key('tab_${b.id}')), findsOneWidget);
    // The two-row shortcut bar is shown.
    expect(find.byKey(const Key('extraKey_ESC')), findsOneWidget);
    expect(find.byKey(const Key('extraKey_CTRL')), findsOneWidget);

    await tester.tap(find.byKey(Key('tab_${b.id}')));
    await settle(tester);
    expect(SessionManager.instance.selectedTerminalId, b.id);

    await tester.tap(find.byKey(Key('tabClose_${b.id}')));
    await settle(tester);
    expect(SessionManager.instance.terminals, [a]);
    expect(find.byKey(Key('tab_${b.id}')), findsNothing);
    expect(find.byType(TerminalTabsScreen), findsOneWidget);

    await tester.tap(find.byKey(Key('tabClose_${a.id}')));
    await settle(tester);
    expect(SessionManager.instance.terminals, isEmpty);
    expect(find.byType(TerminalTabsScreen), findsNothing);
  });

  testWidgets('menu pastes the saved password, disconnect closes the tab', (
    tester,
  ) async {
    final env = await buildEnv(
      tester,
      hosts: [
        Host(
          label: 'web',
          address: 'w',
          username: 'root',
          auth: const AuthRef.password('hunter2'),
        ),
      ],
    );
    late AppSession s;
    late Ui2Connection conn;
    await tester.runAsync(() async {
      final r = await _open(hostsOut.first);
      s = r.$1;
      conn = r.$2;
    });
    expect(env.services.hosts.list(), hasLength(1));
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, s)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('terminalMenu')));
    await settle(tester);
    await tester.tap(find.text('Paste saved password'));
    await settle(tester);
    expect(conn.shells.single.writtenText, 'hunter2');

    await tester.tap(find.byKey(const Key('terminalMenu')));
    await settle(tester);
    await tester.tap(find.text('Disconnect'));
    await settle(tester);
    expect(SessionManager.instance.terminals, isEmpty);
    expect(conn.closed, isTrue);
  });

  testWidgets(
    'a dropped session shows the reconnect banner and Connections offers reconnect',
    (tester) async {
      await buildEnv(tester);
      late AppSession s;
      late Ui2Connection conn;
      await tester.runAsync(() async {
        final r = await _open(
          const Host(id: 'h1', label: 'alpha', address: 'a'),
        );
        s = r.$1;
        conn = r.$2;
      });
      await tester.pumpWidget(launcher((c) => showTerminalTabs(c, s)));
      await tester.tap(find.byKey(const Key('launch')));
      await settle(tester);
      expect(find.byKey(const Key('reconnectBanner')), findsNothing);

      conn.drop();
      await settle(tester);
      expect(s.status, SessionStatus.dropped);
      expect(find.byKey(const Key('reconnectBanner')), findsOneWidget);
      expect(find.byKey(const Key('reconnectButton')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(const Scaffold(body: ConnectionsTab())));
      await tester.pump();
      expect(find.text('alpha'), findsOneWidget);
      expect(find.byKey(Key('reconnect_${s.id}')), findsOneWidget);
      expect(find.byKey(const Key('osTileGeneric')), findsOneWidget);
      await tester.tap(find.byKey(Key('close_${s.id}')));
      await settle(tester);
      expect(find.text('No open connections'), findsOneWidget);
    },
  );
}

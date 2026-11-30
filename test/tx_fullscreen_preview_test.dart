import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_behavior.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

Future<AppSession> _open(Host host) async {
  final conn = Ui2Connection(ChmodSftp());
  final s = SessionManager.instance.create(host, SessionKind.terminal);
  s.attach(conn, shellSession: await conn.openShell());
  return s;
}

void main() {
  testWidgets('terminal: tabs live in one slim top bar, none at the bottom', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      a = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
      b = await _open(const Host(id: 'h2', label: 'beta', address: 'b'));
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    expect(find.byType(SessionTabStrip), findsNothing);
    final screenH = tester.getSize(find.byType(Scaffold).last).height;
    for (final s in [a, b]) {
      final r = tester.getRect(find.byKey(Key('tab_${s.id}')));
      expect(r.bottom, lessThanOrEqualTo(40), reason: 'tab is in the top 40dp');
    }
    expect(tester.getRect(find.byKey(const Key('tabBack'))).bottom, 40);
    expect(find.byKey(const Key('tabAdd')), findsOneWidget);
    expect(find.byKey(const Key('terminalMenu')), findsOneWidget);
    // Extra-keys bar is still there, below the terminal, and nothing sits
    // under it.
    final keys = tester.getRect(find.byKey(const Key('extraKey_ESC')));
    expect(keys.bottom, greaterThan(screenH * 0.8));

    await tester.tap(find.byKey(Key('tab_${b.id}')));
    await settle(tester);
    expect(SessionManager.instance.selectedTerminalId, b.id);
    await tester.tap(find.byKey(Key('tabClose_${b.id}')));
    await settle(tester);
    expect(SessionManager.instance.terminals, [a]);
  });

  test('Fullscreen terminal toggle persists, defaults on', () async {
    SharedPreferences.setMockInitialValues({});
    final p = AppPreferences();
    await p.load();
    expect(p.fullscreenTerminal, isTrue);
    p.setFullscreenTerminal(false);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final p2 = AppPreferences();
    await p2.load();
    expect(p2.fullscreenTerminal, isFalse);
  });

  testWidgets('TerminalBehavior hides bars, restores on release and pause', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences();
    await tester.runAsync(prefs.load);
    final modes = <SystemUiMode>[];
    final b = TerminalBehavior(
      prefs: prefs,
      channel: const MethodChannel('t'),
      onOrientation: (_) {},
      onChrome: modes.add,
    )..attach();
    expect(modes.last, SystemUiMode.immersiveSticky);
    b.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(modes.last, SystemUiMode.edgeToEdge);
    b.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(modes.last, SystemUiMode.immersiveSticky);
    prefs.setFullscreenTerminal(false);
    expect(modes.last, SystemUiMode.edgeToEdge);
    prefs.setFullscreenTerminal(true);
    b.release();
    expect(modes.last, SystemUiMode.edgeToEdge);
  });

  testWidgets('Connections card shows the session output as text', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession s;
    await tester.runAsync(() async {
      s = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
    });
    s.terminal.write('hello preview\r\nsecond line');
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConnectionsTab())),
    );
    await tester.pump();
    expect(find.textContaining('hello preview'), findsOneWidget);
    s.terminal.write('\r\nlive update');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('live update'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });
}

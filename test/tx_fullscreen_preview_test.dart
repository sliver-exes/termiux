import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_behavior.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/session/session_screens.dart';
import 'package:termiux/view/session/session_top_bar.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';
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
    AppPreferences.instance.setExtraKeysBar('always');
    addTearDown(() => AppPreferences.instance.setExtraKeysBar('auto'));
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      a = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
      b = await _open(const Host(id: 'h2', label: 'beta', address: 'b'));
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    expect(find.byType(SessionTopBar), findsOneWidget);
    final screenH = tester.getSize(find.byType(Scaffold).last).height;
    for (final s in [a, b]) {
      final r = tester.getRect(find.byKey(Key('tab_${s.id}')));
      expect(r.bottom, lessThanOrEqualTo(48), reason: 'tab is in the top 48dp');
    }
    expect(tester.getRect(find.byKey(const Key('tabBack'))).bottom, 48);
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
    // The shell stream lives in the real zone, and so does the tile's
    // throttle timer that its output starts.
    (s.shell! as FakeTerminalSession).emit('\r\nlive update');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    expect(find.textContaining('live update'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('extra keys bar: auto follows the keyboard, always, never', (
    tester,
  ) async {
    await buildEnv(tester);
    final prefs = AppPreferences.instance;
    addTearDown(() => prefs.setExtraKeysBar('auto'));
    late AppSession a;
    await tester.runAsync(() async {
      a = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
    });
    final esc = find.byKey(const Key('extraKey_ESC'));
    Future<void> show(double inset) async {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);
    expect(prefs.extraKeysBar, 'auto');
    expect(esc, findsNothing); // keyboard down
    await show(300);
    expect(esc, findsOneWidget); // keyboard up
    await show(0);
    expect(esc, findsNothing);
    prefs.setExtraKeysBar('always');
    await tester.pump();
    expect(esc, findsOneWidget);
    prefs.setExtraKeysBar('never');
    await show(300);
    expect(esc, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    // Let the debounced PTY resize fire.
    await tester.pump(const Duration(milliseconds: 200));
  });

  test('extra keys bar setting persists, defaults to always', () async {
    SharedPreferences.setMockInitialValues({});
    final p = AppPreferences();
    await p.load();
    expect(p.extraKeysBar, 'always');
    p.setExtraKeysBar('never');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final p2 = AppPreferences();
    await p2.load();
    expect(p2.extraKeysBar, 'never');
  });

  testWidgets('session screens cover the bottom nav; SFTP tabs on top', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await buildEnv(tester);
    late AppSession t;
    late AppSession f;
    await tester.runAsync(() async {
      t = await _open(const Host(id: 'h1', label: 'alpha', address: 'a'));
      final conn = Ui2Connection(
        ChmodSftp(
          files: {
            '/readme.txt': [104, 105],
          },
        ),
      );
      f = SessionManager.instance.create(
        const Host(id: 'h2', label: 'beta', address: 'b'),
        SessionKind.sftp,
      );
      f.attach(conn, sftpClient: await conn.openSftp());
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Column(
            children: [
              Expanded(
                child: Navigator(
                  // Like the Vaults tab: a nested navigator.
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (c) => TextButton(
                      key: const Key('goT'),
                      onPressed: () => showSession(c, t),
                      child: const Text('go'),
                    ),
                  ),
                ),
              ),
              NavigationBar(
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.shield), label: 'V'),
                  NavigationDestination(icon: Icon(Icons.dns), label: 'C'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.byKey(const Key('goT')));
    await settle(tester);
    expect(find.byType(TerminalTabsScreen), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsNothing);
    final ctx = tester.element(find.byType(TerminalTabsScreen));
    unawaited(showSession(ctx, f));
    await settle(tester);
    expect(find.byType(SftpTabsScreen), findsOneWidget);
    expect(find.byType(SessionTopBar), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsNothing);
    expect(
      tester.getRect(find.byKey(Key('tab_${f.id}'))).bottom,
      lessThanOrEqualTo(48),
    );
    Navigator.of(
      tester.element(find.byType(SftpTabsScreen)),
      rootNavigator: true,
    ).pop();
    await settle(tester);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
  });
}

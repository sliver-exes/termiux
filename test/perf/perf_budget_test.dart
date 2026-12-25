// Rebuild budgets of the B layer (TX9). Unlike perf_bench_test.dart these
// assert: each test pins a rebuild count the perf rulebook (R-2, R-3, R-4)
// promises, so a regression fails the suite. Counts, never wall-clock time.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';
import 'package:termiux/view/transfer/transfers.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';
import 'package:termiux/view/vault/entry_list_page.dart';

import '../support/ui2_support.dart';

final _rebuilds = <String, int>{};

void _startCount() {
  _rebuilds.clear();
  debugOnRebuildDirtyWidget = (e, builtOnce) {
    final t = e.widget.runtimeType.toString();
    _rebuilds[t] = (_rebuilds[t] ?? 0) + 1;
  };
}

void _stopCount() => debugOnRebuildDirtyWidget = null;

Widget _localized(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

/// Poll answers with a fixed 40%: a second poll changes nothing.
class _Steady extends Ui2Connection {
  _Steady() : super(ChmodSftp());

  @override
  Future<DetachedProgress> pollDetachedTransfer(DetachedJob job) async =>
      const DetachedProgress(status: DetachedStatus.running, percent: 40);
}

TransferRecord _record(int i) => TransferRecord(
  id: 'r$i',
  srcHostId: 's',
  srcLabel: 'a',
  dstHostId: 'd',
  dstLabel: 'b',
  dstAddress: '10.0.0.2',
  paths: const ['/x'],
  destPath: '/z',
  job: DetachedJob(tool: 'rsync', tmp: '/tmp/p$i', marker: 'm$i', pid: i + 1),
  startedAt: DateTime(2026),
);

void main() {
  tearDown(_stopCount);

  testWidgets(
    'terminal output at 200 chunks/s: HomeScreen 0 rebuilds, TerminalPane <= 1',
    (tester) async {
      await buildEnv(tester);
      late AppSession s;
      late FakeTerminalSession shell;
      await tester.runAsync(() async {
        final conn = Ui2Connection(ChmodSftp());
        s = SessionManager.instance.create(
          const Host(id: 'h', label: 'box', address: 'a'),
          SessionKind.terminal,
        );
        shell = await conn.openShell() as FakeTerminalSession;
        s.attach(conn, shellSession: shell);
      });
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_localized(const HomeScreen()));
      await settle(tester, 3);
      unawaited(showTerminalTabs(tester.element(find.byType(HomeScreen)), s));
      await settle(tester, 6);
      expect(find.byType(TerminalTabsScreen), findsOneWidget);

      _startCount();
      for (var i = 0; i < 40; i++) {
        for (var k = 0; k < 10; k++) {
          shell.emit('line ${i * 10 + k} of output from the remote shell\r\n');
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      final home = _rebuilds['HomeScreen'] ?? 0;
      final pane = _rebuilds['TerminalPane'] ?? 0;
      _stopCount();
      expect(home, 0, reason: 'rebuilds: $_rebuilds');
      expect(pane, lessThanOrEqualTo(1), reason: 'rebuilds: $_rebuilds');
    },
  );

  testWidgets('transfers: a poll that changes nothing rebuilds 0 rows', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final c = TransfersController(pollInterval: const Duration(hours: 1));
    final conn = _Steady();
    await tester.runAsync(() async {
      for (var i = 0; i < 100; i++) {
        final r = _record(i);
        c.records.add(r);
        c.watch(r, conn);
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_localized(TransfersScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ListView), findsOneWidget);

    _startCount();
    await tester.runAsync(c.pollOnce);
    await tester.pump(const Duration(milliseconds: 100));
    final rows = _rebuilds['_TransferTile'] ?? 0;
    _stopCount();
    expect(rows, 0, reason: 'rebuilds: $_rebuilds');

    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('vault list with 5000 hosts builds only the visible rows', (
    tester,
  ) async {
    final entries = [
      for (var i = 0; i < 5000; i++)
        ListEntry(
          id: 'h$i',
          title: 'host-$i',
          leading: const Icon(Icons.dns_rounded),
          section: 'Hosts',
          updatedAt: i,
        ),
    ];
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _localized(
        EntryListPage(
          title: 'Hosts',
          entries: () => entries,
          changes: const [],
          empty: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final built = find.byType(InkWell).evaluate().length;
    expect(built, greaterThan(5));
    expect(
      built,
      lessThan(60),
      reason: 'a lazy list builds the visible rows plus the cache extent',
    );
  });

  testWidgets('display size: 20 drag ticks notify once, on release', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    prefs.setDisplayScale(1.0);
    var commits = 0;
    void count() => commits++;
    prefs.addListener(count);
    addTearDown(() {
      prefs.removeListener(count);
      prefs.setDisplayScale(1.0);
    });
    await tester.pumpWidget(
      _localized(
        const Scaffold(
          body: SingleChildScrollView(child: AppearanceSettingsSection()),
        ),
      ),
    );
    final slider = find.byKey(const Key('displaySizeSlider'));
    final g = await tester.startGesture(tester.getCenter(slider));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(4, 0));
      await tester.pump();
    }
    expect(commits, 0, reason: 'no write while dragging');
    await g.up();
    await tester.pump();
    expect(commits, 1);
  });
}

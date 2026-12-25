// Widget benchmarks (debug JIT, headless): timed pumps and rebuild counters
// for the screens that felt laggy. Absolute times are CPU-bound build, layout
// and paint on the test host, not a phone; use them as before/after ratios.
// Results are printed and written to $PERF_OUT (default build/perf/result.json).
// Assertions only guard rebuild counts, never wall-clock time.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/view/connections/connections_tab.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';
import 'package:termiux/view/terminal/terminal_pane.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';
import 'package:termiux/view/vault/entry_list_page.dart';

import '../support/ui2_support.dart';

final _results = <String, Map<String, Object>>{};
final _rebuilds = <String, int>{};
var _rebuildTotal = 0;

void _startCount() {
  _rebuilds.clear();
  _rebuildTotal = 0;
  debugOnRebuildDirtyWidget = (e, builtOnce) {
    _rebuildTotal++;
    final t = e.widget.runtimeType.toString();
    _rebuilds[t] = (_rebuilds[t] ?? 0) + 1;
  };
}

void _stopCount() => debugOnRebuildDirtyWidget = null;

/// Pumps [n] frames of [step], timing each pump (build + layout + paint).
Future<List<int>> _pumps(
  WidgetTester tester,
  int n, {
  Duration step = const Duration(milliseconds: 16),
  Future<void> Function(int i)? before,
}) async {
  final us = <int>[];
  for (var i = 0; i < n; i++) {
    if (before != null) await before(i);
    final sw = Stopwatch()..start();
    await tester.pump(step);
    sw.stop();
    us.add(sw.elapsedMicroseconds);
  }
  return us;
}

void _record(String name, List<int> us, {Map<String, Object>? extra}) {
  final s = [...us]..sort();
  double ms(int v) => v / 1000;
  final total = us.fold<int>(0, (a, b) => a + b);
  _results[name] = {
    'frames': us.length,
    'median_ms': ms(s[s.length ~/ 2]),
    'p95_ms': ms(s[(s.length * 95) ~/ 100 >= s.length ? s.length - 1 : (s.length * 95) ~/ 100]),
    'max_ms': ms(s.last),
    'total_ms': ms(total),
    'rebuilds': _rebuildTotal,
    'top': (_rebuilds.entries.toList()..sort((a, b) => b.value - a.value)).take(6).map((e) => '${e.key}:${e.value}').join(' '),
    ...?extra,
  };
  // ignore: avoid_print
  print('PERF $name ${jsonEncode(_results[name])}');
}

Widget _app(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() {
    final prev = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.toString().contains('overflowed')) prev?.call(d);
    };
    addTearDown(() => FlutterError.onError = prev);
  });

  tearDownAll(() {
    final out = Platform.environment['PERF_OUT'] ?? 'build/perf/result.json';
    File(out)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(_results),
      );
  });

  testWidgets('host list scroll (400 hosts)', (tester) async {
    final entries = [
      for (var i = 0; i < 400; i++)
        ListEntry(
          id: 'h$i',
          title: 'host-${(i * 7919) % 400}',
          leading: const Icon(Icons.dns_rounded),
          section: 'Hosts',
          updatedAt: i,
        ),
    ];
    await tester.pumpWidget(
      _app(
        EntryListPage(
          title: 'Hosts',
          entries: () => entries,
          changes: const [],
          empty: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    _startCount();
    final us = await _pumps(
      tester,
      60,
      before: (i) async {
        final dir = i < 30 ? -1.0 : 1.0;
        await tester.drag(
          find.byType(CustomScrollView),
          Offset(0, 120 * dir),
          warnIfMissed: false,
        );
      },
    );
    _stopCount();
    _record('host_list_scroll', us);
  });

  testWidgets('host list: sort toggle rebuilds (400 hosts)', (tester) async {
    final entries = [
      for (var i = 0; i < 400; i++)
        ListEntry(
          id: 'h$i',
          title: 'Host-${(i * 7919) % 400}',
          leading: const Icon(Icons.dns_rounded),
          section: 'Hosts',
          updatedAt: i,
        ),
    ];
    await tester.pumpWidget(
      _app(
        EntryListPage(
          title: 'Hosts',
          entries: () => entries,
          changes: const [],
          empty: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    _startCount();
    final us = <int>[];
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byKey(const Key('sortButton')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(5, 5));
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 300));
      sw.stop();
      us.add(sw.elapsedMicroseconds);
    }
    _stopCount();
    _record('host_list_sort_menu', us);
  });

  testWidgets('connections: 6 live terminal cards, output at 20 Hz', (
    tester,
  ) async {
    await buildEnv(tester);
    final shells = <FakeTerminalSession>[];
    await tester.runAsync(() async {
      for (var i = 0; i < 6; i++) {
        final conn = Ui2Connection(ChmodSftp());
        final s = SessionManager.instance.create(
          Host(id: 'h$i', label: 'box-$i', address: 'a$i'),
          SessionKind.terminal,
        );
        final shell = await conn.openShell() as FakeTerminalSession;
        s.attach(conn, shellSession: shell);
        shells.add(shell);
      }
    });
    await tester.pumpWidget(_app(const Scaffold(body: ConnectionsTab())));
    await tester.pump(const Duration(milliseconds: 400));
    _startCount();
    final us = await _pumps(
      tester,
      100,
      step: const Duration(milliseconds: 50),
      before: (i) async {
        for (final sh in shells) {
          sh.emit('line $i of output from the remote shell\r\n');
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
      },
    );
    final tiles = _rebuilds['_SessionTile'] ?? 0;
    final lb = _rebuilds['ListenableBuilder'] ?? 0;
    _stopCount();
    _record(
      'connections_cards_output',
      us,
      extra: {'tile_rebuilds': tiles, 'listenable_builder_rebuilds': lb},
    );
  });

  testWidgets('tab switching (4 terminals)', (tester) async {
    await buildEnv(tester);
    final sessions = <AppSession>[];
    await tester.runAsync(() async {
      for (var i = 0; i < 4; i++) {
        final conn = Ui2Connection(ChmodSftp());
        final s = SessionManager.instance.create(
          Host(id: 'h$i', label: 'box-$i', address: 'a$i'),
          SessionKind.terminal,
        );
        s.attach(conn, shellSession: await conn.openShell());
        sessions.add(s);
      }
    });
    await tester.pumpWidget(
      launcher((c) => showTerminalTabs(c, sessions.first)),
    );
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester, 6);
    _startCount();
    final us = <int>[];
    for (var i = 0; i < 12; i++) {
      final target = sessions[(i + 1) % sessions.length];
      await tester.tap(find.byKey(Key('tab_${target.id}')));
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      sw.stop();
      us.add(sw.elapsedMicroseconds);
      us.addAll(await _pumps(tester, 8));
    }
    _stopCount();
    _record('tab_switch', us);
  });

  testWidgets('SFTP list with 2000 entries', (tester) async {
    final files = {
      for (var i = 0; i < 2000; i++) '/f${(i * 7919) % 2000}.txt': [1, 2, 3],
    };
    final c = ChmodSftp(files: files);
    final sw = Stopwatch()..start();
    await tester.pumpWidget(
      _app(SftpScreen(title: 'big', client: c, initialPath: '/')),
    );
    await settle(tester, 4);
    sw.stop();
    _startCount();
    final us = await _pumps(
      tester,
      40,
      before: (i) async {
        await tester.drag(
          find.byType(ListView).first,
          Offset(0, i < 20 ? -150 : 150),
          warnIfMissed: false,
        );
      },
    );
    _stopCount();
    // Search typing: every keystroke re-filters and re-sorts the 2000 rows.
    await tester.tap(find.byKey(const Key('sftpSearch')));
    await tester.pump(const Duration(milliseconds: 300));
    final sortUs = <int>[];
    for (final q in ['f', 'f1', 'f12', 'f123', 'f12', 'f1']) {
      await tester.enterText(find.byType(TextField).first, q);
      final t = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      t.stop();
      sortUs.add(t.elapsedMicroseconds);
    }
    _record(
      'sftp_2000_scroll',
      us,
      extra: {
        'first_load_ms': sw.elapsedMilliseconds,
        'search_frame_median_ms': (sortUs..sort())[sortUs.length ~/ 2] / 1000,
      },
    );
  });

  testWidgets('sheet open (B sheet)', (tester) async {
    await tester.pumpWidget(
      launcher(
        (c) => showBSheet<void>(
          context: c,
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 4; i++) ListTile(title: Text('Item $i')),
            ],
          ),
        ),
      ),
    );
    _startCount();
    final us = <int>[];
    for (var k = 0; k < 5; k++) {
      await tester.tap(find.byKey(const Key('launch')));
      us.addAll(await _pumps(tester, 20));
      await tester.tapAt(const Offset(10, 10));
      await _pumps(tester, 20);
    }
    _stopCount();
    _record('sheet_open', us);
  });

  testWidgets('terminal: keyboard inset animation', (tester) async {
    await buildEnv(tester);
    late AppSession s;
    await tester.runAsync(() async {
      final conn = Ui2Connection(ChmodSftp());
      s = SessionManager.instance.create(
        const Host(id: 'h', label: 'box', address: 'a'),
        SessionKind.terminal,
      );
      s.attach(conn, shellSession: await conn.openShell());
      for (var i = 0; i < 200; i++) {
        s.terminal.write('output line $i with some text to fill the screen\r\n');
      }
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      _app(Scaffold(body: TerminalPane(session: s, onReconnect: () {}))),
    );
    await settle(tester, 3);
    _startCount();
    final us = <int>[];
    for (var k = 0; k < 4; k++) {
      for (var f = 0; f <= 20; f++) {
        tester.view.viewInsets = FakeViewPadding(bottom: 10.0 * f * (k.isEven ? 1 : -1) + (k.isEven ? 0 : 200));
        final sw = Stopwatch()..start();
        await tester.pump(const Duration(milliseconds: 16));
        sw.stop();
        us.add(sw.elapsedMicroseconds);
      }
      await tester.pump(const Duration(milliseconds: 300));
    }
    final tv = _rebuilds['TerminalView'] ?? 0;
    _stopCount();
    _record('terminal_inset', us, extra: {'terminal_view_rebuilds': tv});
  });
}

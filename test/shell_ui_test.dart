import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/app/app_gate.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/app/termiux_app.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/hosts_page.dart';
import 'package:termiux/view/vault/host_editor.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/known_hosts_page.dart';
import 'package:termiux/view/vault/logs_page.dart';
import 'package:termiux/view/vault/snippet_pages.dart';

import 'support/ui_harness.dart';

void main() {
  late Directory dir;
  late Services services;
  setUp(() => dir = Directory.systemTemp.createTempSync('termiux_ui_'));
  // Tests that start writes from widget code finish them with drainWrites
  // before returning; awaiting the store here would starve on fake-async
  // continuations.
  tearDown(() => dir.delete(recursive: true));

  Future<void> boot(WidgetTester tester) async {
    await tester.runAsync(() async => services = await bootServices(dir));
  }

  testWidgets('breakpoint: bottom nav on phones, sidebar from 900 dp', (
    tester,
  ) async {
    await boot(tester);
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('sidebar')), findsNothing);
    for (final l in ['Vaults', 'Connections', 'Settings']) {
      expect(
        find.descendant(of: find.byType(NavigationBar), matching: find.text(l)),
        findsOneWidget,
      );
    }

    setSurface(tester, 1100, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const Key('sidebar_connections')), findsOneWidget);
    expect(find.byKey(const Key('sidebar_settings')), findsOneWidget);

    setSurface(tester, 899, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('empty states: icon, title, help, action', (tester) async {
    await boot(tester);
    setSurface(tester, 420, 800);
    final cases = <(Widget, String)>[
      (const HostsPage(), 'Create host'),
      (const KeychainPage(), 'Add a key or identity'),
      (const ForwardsPage(), 'Set up port forwarding'),
      (const SnippetsPage(), 'Create snippet'),
      (const KnownHostsPage(), 'No known hosts'),
      (const LogsPage(), 'Logs will appear here'),
    ];
    for (final (page, title) in cases) {
      await tester.pumpWidget(themed(page));
      await settle(tester);
      expect(find.text(title), findsOneWidget, reason: title);
      expect(find.byType(Icon), findsWidgets);
    }
    await tester.pumpWidget(themed(const HostsPage()));
    await settle(tester);
    expect(find.byKey(const Key('quickHostField')), findsOneWidget);
    expect(find.byKey(const Key('emptyAction')), findsOneWidget);
  });

  testWidgets('host editor saves a host', (tester) async {
    await boot(tester);
    setSurface(tester, 420, 900);
    await tester.pumpWidget(themed(const HostEditor()));
    await tester.enterText(find.byKey(const Key('hostLabel')), 'web');
    await tester.enterText(find.byKey(const Key('hostAddress')), '10.1.1.1');
    await tester.enterText(find.byKey(const Key('hostUsername')), 'root');
    await tester.enterText(find.byKey(const Key('hostPort')), '2222');
    await tester.enterText(find.byKey(const Key('hostTags')), 'prod, db');
    await tester.enterText(find.byKey(const Key('hostPassword')), 'pw');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('saveHost')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    final saved = services.hosts.list().single;
    expect(saved.label, 'web');
    expect(saved.address, '10.1.1.1');
    expect(saved.port, 2222);
    expect(saved.username, 'root');
    expect(saved.tags, ['prod', 'db']);
    expect(saved.auth?.password, 'pw');
  });

  testWidgets('host editor rejects an empty address', (tester) async {
    await boot(tester);
    await tester.pumpWidget(themed(const HostEditor()));
    await tester.tap(find.byKey(const Key('saveHost')));
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    expect(services.hosts.list(), isEmpty);
  });

  testWidgets('multi-select delete moves hosts to Recently deleted', (
    tester,
  ) async {
    await boot(tester);
    late Host a, b;
    await tester.runAsync(() async {
      a = await services.hosts.save(const Host(label: 'alpha', address: 'a'));
      b = await services.hosts.save(const Host(label: 'beta', address: 'b'));
      await services.hosts.save(const Host(label: 'gamma', address: 'g'));
    });
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HostsPage()));
    await settle(tester);

    await tester.longPress(find.byKey(Key('entry_${a.id}')));
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byKey(Key('entry_${b.id}')));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byKey(const Key('selectionDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmDelete')));
    await tester.pump(); // resumes _deleteSelected after the dialog closes
    // Deletes run sequentially through encrypted writes whose continuations
    // live in the fake-async zone, so alternate real waiting with pumping.
    // The snackbar appears only after every delete (and its write) finished.
    final done = find.textContaining('to Recently deleted');
    for (var i = 0; i < 200 && done.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await settle(tester);
    await drainWrites(tester, services.store);
    await settle(tester);

    expect(services.hosts.list().map((h) => h.label), ['gamma']);
    expect(
      services.store.trash().map((r) => r.id).toSet(),
      {a.id, b.id},
    );
    expect(find.text('alpha'), findsNothing);
    expect(find.text('gamma'), findsOneWidget);
  });

  testWidgets('group card opens its hosts; hosts list shows Groups first', (
    tester,
  ) async {
    await boot(tester);
    await tester.runAsync(() async {
      final g = await services.groups.save(const HostGroup(name: 'Servers'));
      await services.hosts.save(
        Host(label: 'web-1', address: '10.0.0.1', groupId: g.id),
      );
      await services.hosts.save(const Host(label: 'db-1', address: '10.0.0.2'));
    });
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HostsPage()));
    await settle(tester);
    expect(find.text('Groups'), findsOneWidget);
    expect(find.text('Servers'), findsOneWidget);
    expect(find.text('db-1'), findsOneWidget);
    expect(find.text('web-1'), findsNothing);
    await tester.tap(find.text('Servers'));
    await tester.pumpAndSettle();
    expect(find.text('web-1'), findsOneWidget);
  });

  testWidgets('welcome offers Continue without sync, then the shell', (
    tester,
  ) async {
    await boot(tester);
    setSurface(tester, 420, 800);
    SharedPreferences.setMockInitialValues({}); // not onboarded yet
    await tester.pumpWidget(const TermiuxApp());
    await settle(tester);
    await tester.tap(find.byKey(const Key('getStarted')));
    await tester.pump();
    expect(find.byKey(const Key('continueLocal')), findsOneWidget);
    expect(find.text('Continue without sync'), findsOneWidget);
    await tester.tap(find.byKey(const Key('continueLocal')));
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(onboardedPrefKey, 'termiux.onboarded');
  });
}

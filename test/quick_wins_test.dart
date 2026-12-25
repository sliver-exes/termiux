import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/settings/terminal_behavior.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/session/session_service.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/home/welcome_screen.dart';
import 'package:termiux/view/settings/backup_sync_page.dart';
import 'package:termiux/view/settings/restore_flow.dart';
import 'package:termiux/view/settings/settings_screen.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/terminal/host_picker_sheet.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';
import 'package:termiux/view/vault/entry_list_page.dart';
import 'package:termiux/view/vault/snippet_pages.dart';

import 'support/ui2_support.dart' as u2;
import 'support/ui_harness.dart';

void main() {
  tearDown(() {
    AppPreferences.instance.setConfirmDelete(false);
  });

  // T1: notification actions reach the session manager.
  test('notification tap asks for Connections, Disconnect all closes', () async {
    final bridge = SessionServiceBridge(enabled: false);
    final manager = SessionManager(service: bridge);
    expect(manager.openConnectionsRequests.value, 0);
    bridge.handleAction('openConnections');
    expect(manager.openConnectionsRequests.value, 1);

    manager.create(const Host(id: 'h', label: 'a', address: 'a'), SessionKind.terminal);
    expect(manager.sessions, hasLength(1));
    bridge.handleAction('disconnectAll');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(manager.sessions, isEmpty);
  });

  // T2: Recent hosts first.
  testWidgets('host picker lists recent hosts first and a tap picks one', (
    tester,
  ) async {
    const a = Host(id: 'a', label: 'alpha', address: 'a');
    const b = Host(id: 'b', label: 'beta', address: 'b');
    const c = Host(id: 'c', label: 'gamma', address: 'c');
    Host? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open'),
              onPressed: () async {
                picked = await showModalBottomSheet<Host>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const HostPickerSheet(
                    hosts: [a, b, c],
                    recentIds: ['c'],
                  ),
                );
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tabRecentHeader')), findsOneWidget);
    final cy = tester.getTopLeft(find.byKey(const Key('tabHost_c'))).dy;
    final ay = tester.getTopLeft(find.byKey(const Key('tabHost_a'))).dy;
    expect(cy, lessThan(ay));
    await tester.tap(find.byKey(const Key('tabHost_c')));
    await tester.pumpAndSettle();
    expect(picked, c);
  });

  test('recent host ids are newest first, unique and capped', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = AppSettingsRepository.instance;
    for (final id in ['1', '2', '3', '4', '5', '6', '3']) {
      await repo.pushRecentHost(id);
    }
    expect(await repo.getRecentHostIds(), ['3', '6', '5', '4', '2']);
  });

  // T3 + T4: Undo, and the confirmation only where it is still wanted.
  Future<List<String>> pumpList(
    WidgetTester tester, {
    required bool skippable,
  }) async {
    final log = <String>[];
    setSurface(tester, 420, 800);
    await tester.pumpWidget(
      themed(
        EntryListPage(
          title: 'Things',
          deleteNoun: 'item',
          changes: const [],
          empty: (_) => const SizedBox(),
          entries: () => [
            ListEntry(
              id: 'x',
              title: 'thing',
              leading: const SizedBox(),
              delete: () async => log.add('delete'),
              restore: () async => log.add('restore'),
              skipConfirmWhenAllowed: skippable,
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.longPress(find.byKey(const Key('entry_x')));
    await tester.pump();
    return log;
  }

  testWidgets('system back clears the selection before leaving the page', (
    tester,
  ) async {
    await pumpList(tester, skippable: true);
    expect(find.byKey(const Key('selectionBar')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('selectionBar')), findsNothing);
    expect(find.text('thing'), findsOneWidget);
  });

  testWidgets('deleting a host-like row skips the dialog and offers Undo', (
    tester,
  ) async {
    final log = await pumpList(tester, skippable: true);
    await tester.tap(find.byKey(const Key('selectionDelete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirmDelete')), findsNothing);
    expect(log, ['delete']);
    expect(find.text('Moved 1 item to Recently deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(log, ['delete', 'restore']);
  });

  testWidgets('keys and identities always confirm', (tester) async {
    final log = await pumpList(tester, skippable: false);
    await tester.tap(find.byKey(const Key('selectionDelete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirmDelete')), findsOneWidget);
    expect(log, isEmpty);
    await tester.tap(find.byKey(const Key('confirmDelete')));
    await tester.pumpAndSettle();
    expect(log, ['delete']);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('the setting brings the host confirmation back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.instance.setConfirmDelete(true);
    final log = await pumpList(tester, skippable: true);
    await tester.tap(find.byKey(const Key('selectionDelete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirmDelete')), findsOneWidget);
    expect(log, isEmpty);
  });

  // T5: passphrase note before sync setup.
  testWidgets('Set up sync shows the passphrase note first', (tester) async {
    _record = null;
    setSurface(tester, 420, 800);
    await tester.pumpWidget(
      themed(
        WelcomeScreen(
          onDone: ({required bool openSync}) => _record = openSync,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('getStarted')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setUpSync')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('syncPassphraseNote')), findsOneWidget);
    expect(find.textContaining('cannot be recovered'), findsOneWidget);
    expect(_record, isNull);
    await tester.tap(find.byKey(const Key('syncInfoContinue')));
    await tester.pumpAndSettle();
    expect(_record, isTrue);
  });

  // T6: empty snippets sheet.
  testWidgets('empty snippets sheet names Vaults > Snippets and can add', (
    tester,
  ) async {
    await u2.buildEnv(tester, hosts: [const Host(id: 'h1', label: 'web', address: 'w')]);
    late AppSession s;
    await tester.runAsync(() async {
      final conn = u2.Ui2Connection(u2.ChmodSftp());
      s = SessionManager.instance.create(u2.hostsOut.first, SessionKind.terminal);
      s.attach(conn, shellSession: await conn.openShell());
    });
    await tester.pumpWidget(u2.launcher((c) => showTerminalTabs(c, s)));
    await tester.tap(find.byKey(const Key('launch')));
    await u2.settle(tester);
    await tester.tap(find.byKey(const Key('terminalMenu')));
    await u2.settle(tester);
    await tester.tap(find.text('Snippets'));
    await u2.settle(tester);
    expect(find.textContaining('Vaults > Snippets'), findsOneWidget);
    await tester.tap(find.byKey(const Key('newSnippet')));
    await u2.settle(tester);
    expect(find.byType(SnippetEditor), findsOneWidget);
  });

  // T7: session badge.
  testWidgets('Connections nav item shows the live session count', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('termiux_qw_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() async => await bootServices(dir));
    final manager = SessionManager(service: SessionServiceBridge(enabled: false));
    SessionManager.forTest(manager);
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    final badge = find.byKey(const Key('sessionBadge'));
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    manager.create(const Host(id: 'h', label: 'a', address: 'a'), SessionKind.terminal);
    await tester.pump();
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    expect(find.descendant(of: badge, matching: find.text('1')), findsOneWidget);
  });

  testWidgets('a notification tap switches to Connections', (tester) async {
    final dir = Directory.systemTemp.createTempSync('termiux_qw_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() async => await bootServices(dir));
    final bridge = SessionServiceBridge(enabled: false);
    SessionManager.forTest(SessionManager(service: bridge));
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    bridge.handleAction('openConnections');
    await settle(tester);
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.selectedIndex, 1);
  });

  // T8: keep screen on and orientation.
  testWidgets('terminal behaviour applies keep-screen-on and orientation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('termiux/test_privacy');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final prefs = AppPreferences();
    final seen = <List<DeviceOrientation>>[];
    final b = TerminalBehavior(
      prefs: prefs,
      channel: channel,
      onOrientation: seen.add,
    );
    b.attach();
    expect(seen.last, isEmpty); // default: follow the device
    prefs.setOrientation('landscape');
    expect(seen.last, [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    prefs.setKeepScreenOn(true);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    expect(calls.last.method, 'setKeepScreenOn');
    expect((calls.last.arguments as Map)['on'], isTrue);
    b.release();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    expect(seen.last, isEmpty);
    expect((calls.last.arguments as Map)['on'], isFalse);
  });

  // T9 + T4 + T8 UI: Settings list.
  testWidgets('Settings has one Backup & sync row that drills in', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('termiux_qw_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() async => await bootServices(dir));
    setSurface(tester, 420, 2400);
    await tester.pumpWidget(themed(const SettingsScreen()));
    await settle(tester);
    expect(find.byKey(const Key('backupSyncRow')), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
    expect(find.byKey(const Key('keepScreenOnSwitch')), findsOneWidget);
    expect(find.byKey(const Key('terminalOrientationTile')), findsOneWidget);
    expect(find.byKey(const Key('confirmDeleteSwitch')), findsOneWidget);
    expect(
      tester
          .widget<SettingsSwitchRow>(find.byKey(const Key('keepScreenOnSwitch')))
          .value,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('backupSyncRow')));
    await settle(tester);
    expect(find.byType(BackupSyncPage), findsOneWidget);
    expect(find.text('Backup & sync'), findsWidgets);
  });

  testWidgets('Settings: orientation and back buffer rows open choices', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('termiux_qw_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() async => await bootServices(dir));
    setSurface(tester, 420, 2400);
    await tester.pumpWidget(themed(const SettingsScreen()));
    await settle(tester);
    await tester.tap(find.byKey(const Key('terminalOrientationTile')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('orientation_portrait')));
    await settle(tester);
    expect(AppPreferences.instance.orientation, 'portrait');
    await tester.tap(find.byKey(const Key('terminalScrollbackTile')));
    await settle(tester);
    expect(find.byKey(const Key('scrollback_1000')), findsOneWidget);
    await tester.tap(find.byKey(const Key('scrollback_10000')));
    await settle(tester);
    expect(find.text('10000 lines'), findsOneWidget);
    await tester.tap(find.byKey(const Key('appearanceRow')));
    await settle(tester);
    expect(find.byKey(const Key('reduceTransparencySwitch')), findsOneWidget);
  });

  // T10: distinct restore errors.
  test('restore errors are told apart', () {
    expect(
      describeRestoreError(const WrongPassphraseException()),
      contains('Wrong passphrase'),
    );
    expect(
      describeRestoreError(const SyncException('Unsupported backup format.')),
      contains('newer version'),
    );
    expect(
      describeRestoreError(const SyncException('The backup file is damaged.')),
      contains('damaged'),
    );
    expect(
      describeRestoreError(const SyncException('Not a Termiux backup file.')),
      'Not a Termiux backup file.',
    );
  });
}

bool? _record;

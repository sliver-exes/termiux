import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/testing/fake_rclone.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';
import 'package:termiux/view/settings/recently_deleted_screen.dart';

import 'support/sync_device.dart';

void main() {
  late Directory tmp;
  final devices = <SyncDevice>[];
  setUp(() => tmp = Directory.systemTemp.createTempSync('termiux_trash_ui_'));
  tearDown(() async {
    // Wait for in-flight store writes (restore/purge) before the directory
    // goes away; deleting it first made the write fail at random.
    for (final d in devices) {
      await d.store.flush();
    }
    devices.clear();
    await tmp.delete(recursive: true);
  });

  Future<SyncDevice> boot(WidgetTester tester) async {
    late SyncDevice d;
    await tester.runAsync(() async {
      d = await SyncDevice.create(
        'a',
        FakeRclone(Directory('${tmp.path}/r')..createSync()),
        tmp,
        clock: () => DateTime.now().millisecondsSinceEpoch,
      );
      await d.host('h1', 'prod-db');
      await d.host('h2', 'staging');
      await d.store.delete('h1');
      await d.store.delete('h2');
    });
    devices.add(d);
    return d;
  }

  testWidgets('Recently deleted: restore and delete forever', (tester) async {
    final d = await boot(tester);
    await tester.pumpWidget(
      MaterialApp(home: RecentlyDeletedScreen(store: d.store)),
    );
    expect(find.text('prod-db'), findsOneWidget);
    expect(find.textContaining('by this device'), findsNWidgets(2));

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('restore_h1')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('prod-db'), findsNothing);
    expect(d.store.get('h1')!.deleted, isFalse);

    await tester.tap(find.byKey(const Key('forever_h2')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete forever').last);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(d.store.get('h2')!.data, isEmpty);
    expect(find.byKey(const Key('trashEmpty')), findsOneWidget);
  });

  testWidgets('Backups section says Cloud sync off in local-only mode', (
    tester,
  ) async {
    final d = await boot(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupSettingsSection(service: d.backup),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('Cloud sync off'), findsOneWidget);
    expect(find.byKey(const Key('backupPassword')), findsOneWidget);
    expect(find.text('2 item(s), kept 90 days'), findsOneWidget);
  });
}

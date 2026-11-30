import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/testing/fake_rclone.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';

import 'support/sync_device.dart';

void main() {
  test('backupAgeLabel and backupIsStale', () {
    final now = DateTime(2026, 11, 30, 12);
    expect(backupAgeLabel(now, now), 'just now');
    expect(backupAgeLabel(now.subtract(const Duration(minutes: 5)), now), '5 min ago');
    expect(backupAgeLabel(now.subtract(const Duration(hours: 3)), now), '3 h ago');
    expect(backupAgeLabel(now.subtract(const Duration(days: 12)), now), '12 days ago');
    expect(backupIsStale(now.subtract(const Duration(days: 7)), now), isFalse);
    expect(backupIsStale(now.subtract(const Duration(days: 8)), now), isTrue);
  });

  testWidgets('TX7: Backups shows the age and flags an old backup', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('termiux_tx7_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    late SyncDevice d;
    await tester.runAsync(() async {
      d = await SyncDevice.create(
        'a',
        FakeRclone(Directory('${tmp.path}/r')..createSync()),
        tmp,
        clock: () => DateTime.now().millisecondsSinceEpoch,
      );
      await d.backup.update(
        (s) => s.lastBackupAt = DateTime.now()
            .subtract(const Duration(days: 12))
            .millisecondsSinceEpoch,
      );
    });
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
    expect(find.text('Last backup 12 days ago'), findsOneWidget);
    expect(find.byKey(const Key('backupStale')), findsOneWidget);
    expect(find.byKey(const Key('backupNow')), findsOneWidget);
  });
}

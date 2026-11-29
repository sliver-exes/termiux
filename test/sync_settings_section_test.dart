import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/sync/sync_file_picker.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';
import 'package:termiux/view/settings/sync_settings_section.dart';

import 'support/sync_device.dart';

class _NoPicker implements SyncFilePicker {
  @override
  Future<String?> pickBackup() async => null;
  @override
  Future<String?> pickRcloneConf() async => null;
  @override
  Future<String?> pickBackupFolder() async => null;
  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async => false;
}

void main() {
  late Directory tmp;
  late FakeRclone rclone;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_sync_ui_');
    rclone = FakeRclone(Directory(p.join(tmp.path, 'remote'))..createSync());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<SyncDevice> boot(WidgetTester tester, {bool withRemote = true}) async {
    late SyncDevice d;
    await tester.runAsync(() async {
      d = await SyncDevice.create(
        'a',
        rclone,
        tmp,
        clock: () => DateTime.now().millisecondsSinceEpoch,
        config: withRemote
            ? const SyncConfig(remote: 'fake', folder: 'sync')
            : null,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyncSettingsSection(engine: d.engine, picker: _NoPicker()),
          ),
        ),
      ),
    );
    return d;
  }

  testWidgets('not set up, then create vault from the UI', (tester) async {
    final d = await boot(tester);
    expect(find.text('Remote chosen, no vault joined'), findsOneWidget);
    expect(find.byKey(const Key('syncNow')), findsNothing);

    await tester.tap(find.byKey(const Key('syncCreate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('newPassphrase')), 'short');
    await tester.pump();
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('newPassphrase')),
      'correct horse battery',
    );
    await tester.enterText(
      find.byKey(const Key('confirmPassphrase')),
      'correct horse batterX',
    );
    await tester.pump();
    expect(find.text('Does not match'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('passphraseConfirm')))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('confirmPassphrase')),
      'correct horse battery',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('passphraseConfirm')));
    await settle(tester);

    expect(d.engine.isConfigured, isTrue);
    expect(find.byKey(const Key('syncNow')), findsOneWidget);
    expect(find.textContaining('Synced'), findsWidgets);
    expect(find.byKey(const Key('syncChange')), findsOneWidget);
  });

  testWidgets('join with a wrong passphrase shows an error', (tester) async {
    // A vault made elsewhere.
    late SyncDevice other;
    await tester.runAsync(() async {
      other = await SyncDevice.create(
        'other',
        rclone,
        tmp,
        clock: () => DateTime.now().millisecondsSinceEpoch,
        config: const SyncConfig(remote: 'fake', folder: 'sync'),
      );
      await other.engine.createVault('correct horse battery');
    });
    final d = await boot(tester);
    await tester.tap(find.byKey(const Key('syncJoin')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('passphraseField')),
      'not the passphrase',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Wrong passphrase for this vault.'), findsOneWidget);
    expect(d.engine.isConfigured, isFalse);
  });
}

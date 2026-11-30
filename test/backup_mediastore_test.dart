import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/sync/backup_errors.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';

import 'support/sync_device.dart';

const _pass = 'correct horse battery';

/// In-memory stand-in for the native MediaStore side of `termiux/downloads`.
class FakeMediaStore {
  /// name -> bytes, only Downloads/Termiux/backups.
  final Map<String, Uint8List> files = {};
  final List<String> calls = [];
  bool failPublish = false;

  Future<Object?> handle(MethodCall c) async {
    calls.add(c.method);
    final a = (c.arguments as Map?)?.cast<String, Object?>() ?? {};
    switch (c.method) {
      case 'publish':
        if (failPublish) {
          throw PlatformException(code: 'publish_failed', message: 'nope');
        }
        expect(a['subdir'], 'backups');
        // Bytes were written to the cache file first.
        files[a['name']! as String] = File(
          a['path']! as String,
        ).readAsBytesSync();
        return {
          'name': a['name'],
          'uri': 'content://dl/${a['name']}',
          'location': 'Downloads/Termiux/backups/${a['name']}',
        };
      case 'list':
        final prefix = a['prefix']! as String;
        return [
          for (final n in files.keys)
            if (n.startsWith(prefix)) {'name': n, 'uri': 'content://dl/$n'},
        ];
      case 'delete':
        files.remove((a['uri']! as String).substring('content://dl/'.length));
        return null;
      case 'read':
        return files[(a['uri']! as String).substring('content://dl/'.length)];
    }
    throw MissingPluginException();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late FakeMediaStore ms;
  late MethodChannel channel;
  late int now;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_ms_');
    ms = FakeMediaStore();
    channel = const MethodChannel('termiux/test-downloads');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, ms.handle);
    now = 10 * 24 * 60 * 60 * 1000;
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    tmp.deleteSync(recursive: true);
  });

  Future<SyncDevice> device() async {
    final d = await SyncDevice.create(
      'a',
      FakeRclone(Directory(p.join(tmp.path, 'remote'))..createSync()),
      tmp,
      clock: () => now,
      config: const SyncConfig(remote: 'fake', folder: 'sync'),
      mediaStore: channel,
    );
    await d.engine.createVault(_pass);
    return d;
  }

  group('MediaStore backups', () {
    test('rotation deletes only old termiux-auto-*, never manual', () async {
      final a = await device();
      await a.backup.update((s) {
        s.keep = 3;
        s.cloudEnabled = false;
      });
      // A foreign file in the folder must survive too.
      ms.files['other.txt'] = Uint8List(1);
      await a.backup.runNow(manual: true);
      for (var i = 0; i < 5; i++) {
        now += 1000;
        await a.backup.runNow();
      }
      final names = ms.files.keys.toList()..sort();
      expect(names.where((n) => n.startsWith('termiux-auto-')), hasLength(3));
      expect(names.where((n) => n.startsWith('termiux-backup-')), hasLength(1));
      expect(names, contains('other.txt'));
      // The newest three are kept.
      expect(
        names.firstWhere((n) => n.startsWith('termiux-auto-')),
        contains('1970-01-11-000003'),
      );
      // Written through publish, no dart:io write to shared storage.
      expect(ms.calls.where((c) => c == 'publish'), hasLength(6));
      expect(
        Directory(p.join(a.dir.path, 'cache', 'backups')).listSync(),
        isEmpty,
      );
    });

    test('list and restore read through the channel', () async {
      final a = await device();
      await a.backup.update((s) => s.cloudEnabled = false);
      await a.backup.runNow(manual: true);
      final found = await a.backup.list();
      expect(found, hasLength(1));
      expect(found.single.name, startsWith('termiux-backup-'));
      final bytes = await a.backup.read(found.single);
      expect(a.backup.preview(bytes).createdAt, now);
    });

    test('a collision gets a new name instead of overwriting', () async {
      final a = await device();
      await a.backup.update((s) => s.cloudEnabled = false);
      await a.backup.runNow();
      await a.backup.runNow();
      expect(ms.files.keys.where((n) => n.startsWith('termiux-auto-')), hasLength(2));
    });

    test('old shared-storage folder migrates to the default', () async {
      final a = await device();
      await a.backup.update((s) => s.localDir = '/storage/emulated/0/Termiux');
      await a.backup.init();
      expect(a.backup.settings.localDir, isNull);
      expect(await a.backup.localDirPath(), 'Downloads/Termiux/backups');
    });

    test('the app-private folder is kept and stays on dart:io', () async {
      final a = await device();
      const priv =
          '/storage/emulated/0/Android/data/com.sliverexes.termiux/files/backups';
      expect(isSharedStoragePath(priv), isFalse);
      expect(isSharedStoragePath('/sdcard/Termiux'), isTrue);
      final own = p.join(tmp.path, 'private');
      await a.backup.update((s) {
        s.localDir = own;
        s.cloudEnabled = false;
      });
      await a.backup.init();
      expect(a.backup.settings.localDir, own);
      await a.backup.runNow();
      expect(ms.files, isEmpty);
      expect(Directory(own).listSync(), hasLength(1));
    });

    test('a failed publish becomes a friendly error with a Fix', () async {
      final a = await device();
      await a.backup.update((s) => s.cloudEnabled = false);
      ms.failPublish = true;
      await expectLater(a.backup.runNow(), throwsA(isA<SyncException>()));
      expect(a.backup.settings.lastError, isNot(contains('PlatformException')));
      expect(a.backup.settings.lastError, startsWith('Local: '));
    });
  });

  group('friendlyBackupError', () {
    test('the scoped-storage failure from the phone', () {
      final e = PathAccessException(
        '/storage/emulated/0/Termiux/termiux-auto-x.tvault.part',
        OSError('Operation not permitted', 1),
        'Cannot open file',
      );
      final f = friendlyBackupError(e, android: true);
      expect(f.message, isNot(contains('PathAccessException')));
      expect(f.message, contains('cannot write'));
      expect(f.fix, BackupFix.useDefaultFolder);
      expect(
        friendlyBackupError(e).fix,
        BackupFix.chooseFolder,
        reason: 'off Android the user picks another folder',
      );
    });

    test('other cases', () {
      expect(
        friendlyBackupError(
          const FileSystemException('x', '/a', OSError('No space left', 28)),
        ).message,
        contains('free space'),
      );
      expect(
        friendlyBackupError(
          const SyncException('Set a backup password first (x).'),
        ).fix,
        BackupFix.setPassword,
      );
      expect(
        friendlyBackupError(
          PlatformException(code: 'permission_denied', message: 'x'),
        ).fix,
        BackupFix.useDefaultFolder,
      );
      final other = friendlyBackupError(StateError('boom'));
      expect(other.fix, isNull);
      expect(other.message, contains('failed'));
    });
  });
}

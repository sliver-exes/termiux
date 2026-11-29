import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';

import 'support/sync_device.dart';

const _cfg = SyncConfig(remote: 'fake', folder: 'sync');
const _day = 24 * 60 * 60 * 1000;

void main() {
  late Directory tmp;
  late Directory remoteRoot;
  late FakeRclone rclone;
  late int now;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_sync_');
    remoteRoot = Directory(p.join(tmp.path, 'remote'))..createSync();
    rclone = FakeRclone(remoteRoot);
    now = 1000000;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<SyncDevice> device(String name) => SyncDevice.create(
    name,
    rclone,
    tmp,
    clock: () => now,
    config: _cfg,
  );

  Directory recordsDir([String dir = 'records']) =>
      Directory(p.join(remoteRoot.path, 'sync', 'termiux', dir));

  File vaultFile() =>
      File(p.join(remoteRoot.path, 'sync', 'termiux', 'vault.json'));

  Future<(SyncDevice, SyncDevice)> pair() async {
    final a = await device('a');
    final b = await device('b');
    await a.engine.createVault('correct horse battery');
    await b.engine.joinVault('correct horse battery');
    return (a, b);
  }

  group('setup', () {
    test('create writes a header without secrets and uploads records', () async {
      final a = await device('a');
      await a.host('h1', 'prod');
      await a.engine.createVault('correct horse battery');

      expect(a.engine.isConfigured, isTrue);
      final header = vaultFile().readAsStringSync();
      expect(header, isNot(contains('correct horse')));
      final j = jsonDecode(header) as Map<String, Object?>;
      expect(j.keys, containsAll(['format', 'kdf', 'salt', 'check']));
      expect(recordsDir().listSync().map((e) => p.basename(e.path)), [
        'h1.bin',
      ]);
      // Sealed: the label is not readable on the remote.
      expect(
        File(p.join(recordsDir().path, 'h1.bin')).readAsStringSync(
          encoding: latin1,
        ),
        isNot(contains('prod')),
      );
      expect(a.engine.pendingCount, 0);
    });

    test('create refuses when a vault already exists', () async {
      final a = await device('a');
      await a.engine.createVault('correct horse battery');
      final b = await device('b');
      expect(
        () => b.engine.createVault('another passphrase'),
        throwsA(isA<VaultExistsException>()),
      );
    });

    test('join with a wrong passphrase merges nothing', () async {
      final a = await device('a');
      await a.host('h1', 'prod');
      await a.engine.createVault('correct horse battery');
      final b = await device('b');
      await b.host('own', 'local-only');
      rclone.log.clear();

      await expectLater(
        b.engine.joinVault('wrong passphrase!'),
        throwsA(isA<WrongPassphraseException>()),
      );
      expect(b.engine.isConfigured, isFalse);
      expect(b.store.get('h1'), isNull);
      expect(rclone.log.where((c) => c.first == 'copy'), isEmpty);
      // And the right one works.
      await b.engine.joinVault('correct horse battery');
      expect(b.label('h1'), 'prod');
      expect(a.store.get('own'), isNull); // not yet synced back to a
      await a.engine.syncNow();
      expect(a.label('own'), 'local-only');
    });

    test('join without a vault fails cleanly', () async {
      final b = await device('b');
      await expectLater(
        b.engine.joinVault('x' * 10),
        throwsA(isA<NoVaultException>()),
      );
    });

    test('forget removes sync state only', () async {
      final (a, _) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      await a.engine.forget();
      expect(a.engine.isConfigured, isFalse);
      expect(a.engine.hasRemote, isFalse);
      expect(a.label('h1'), 'prod');
      expect(recordsDir().existsSync(), isTrue);
      expect(await a.engine.stateStore.readKey(), isNull);
    });
  });

  group('merge', () {
    test('concurrent edits to different records both survive', () async {
      final (a, b) = await pair();
      await a.host('h1', 'from-a');
      await b.host('h2', 'from-b');
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();
      for (final d in [a, b]) {
        expect(d.label('h1'), 'from-a');
        expect(d.label('h2'), 'from-b');
      }
    });

    test('same record: later updatedAt wins', () async {
      final (a, b) = await pair();
      await a.host('h1', 'v1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      now += 10;
      await a.host('h1', 'a-edit');
      now += 10;
      await b.host('h1', 'b-edit');
      await a.engine.syncNow();
      final r = await b.engine.syncNow(); // b pushed? a's older edit loses
      await a.engine.syncNow();
      expect(r.conflictsResolved, 1);
      expect(a.label('h1'), 'b-edit');
      expect(b.label('h1'), 'b-edit');
    });

    test('equal updatedAt: higher deviceId wins', () async {
      final (a, b) = await pair();
      now += 10;
      await a.host('h1', 'a-edit');
      await b.host('h1', 'b-edit'); // same millisecond
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();
      expect(a.label('h1'), 'b-edit'); // dev-b > dev-a
      expect(b.label('h1'), 'b-edit');
    });

    test('equal updatedAt: a tombstone beats a live record', () async {
      final (a, b) = await pair();
      await b.host('h1', 'live-b');
      await a.host('h1', 'x');
      await a.engine.syncNow();
      await b.engine.syncNow();
      now += 10;
      await a.store.delete('h1'); // dev-a (lower id) deletes
      await b.host('h1', 'live-b2'); // dev-b edits in the same ms
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();
      expect(a.store.get('h1')!.deleted, isTrue);
      expect(b.store.get('h1')!.deleted, isTrue);
    });

    test('a delete propagates', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.label('h1'), 'prod');
      now += 10;
      await a.store.delete('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.store.get('h1')!.deleted, isTrue);
      expect(b.store.query(RecordType.host), isEmpty);
    });

    test('syncing again changes nothing and uploads nothing', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      await b.engine.syncNow();
      rclone.log.clear();
      final r1 = await a.engine.syncNow();
      final r2 = await b.engine.syncNow();
      for (final r in [r1, r2]) {
        expect([r.pushed, r.pulled], [0, 0]);
      }
      expect(rclone.log.where((c) => c.first == 'copy'), isEmpty);
    });

    test('a stale overwrite of the remote file is repaired', () async {
      final (a, b) = await pair();
      await a.host('h1', 'v1');
      await a.engine.syncNow();
      final file = File(p.join(recordsDir().path, 'h1.bin'));
      final v1 = file.readAsBytesSync();
      now += 10;
      await a.host('h1', 'v2');
      await a.engine.syncNow();
      // Another device's blind upload puts the older version back.
      file.writeAsBytesSync(v1);
      final r = await a.engine.syncNow();
      expect(r.pushed, 1); // local v2 won and was pushed again
      await b.engine.syncNow();
      expect(b.label('h1'), 'v2');
    });

    test('full sync refetches even when signatures look unchanged', () async {
      final (a, _) = await pair();
      await a.host('h1', 'v1');
      await a.engine.syncNow();
      rclone.log.clear();
      await a.engine.syncNow(full: true);
      expect(rclone.log.where((c) => c.first == 'copy'), hasLength(1));
    });
  });

  group('robustness', () {
    test('an interrupted upload is retried and loses nothing', () async {
      final (a, b) = await pair();
      for (var i = 0; i < 3; i++) {
        await a.host('h$i', 'v$i');
      }
      rclone.failCopyAfterFiles = 1;
      await expectLater(a.engine.syncNow(), throwsA(isA<SyncException>()));
      expect(a.engine.state.error, isNotNull);
      expect(a.engine.pendingCount, 3); // unknown which landed: all pending
      await a.engine.syncNow();
      expect(a.engine.pendingCount, 0);
      expect(a.engine.state.error, isNull);
      await b.engine.syncNow();
      expect(b.store.query(RecordType.host), hasLength(3));
    });

    test('offline: error recorded, data intact, recovers', () async {
      final (a, _) = await pair();
      await a.host('h1', 'prod');
      rclone.offline = true;
      await expectLater(a.engine.syncNow(), throwsA(isA<SyncException>()));
      expect(a.engine.state.error, isNotNull);
      expect(a.label('h1'), 'prod');
      rclone.offline = false;
      await a.engine.syncNow();
      expect(a.engine.state.error, isNull);
      expect(File(p.join(recordsDir().path, 'h1.bin')).existsSync(), isTrue);
    });

    test('never deletes remote files during a normal sync', () async {
      final (a, b) = await pair();
      await a.host('h1', 'x');
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.store.delete('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(
        rclone.log.where((c) => {'deletefile', 'purge', 'delete'}.contains(c.first)),
        isEmpty,
      );
      expect(recordsDir().listSync(), hasLength(1));
    });

    test('a corrupt or swapped remote file is skipped, others merge', () async {
      final (a, b) = await pair();
      await a.host('h1', 'one');
      await a.host('h2', 'two');
      await a.engine.syncNow();
      // Swap files: AAD binds each ciphertext to its id.
      final f1 = File(p.join(recordsDir().path, 'h1.bin'));
      final f2 = File(p.join(recordsDir().path, 'h2.bin'));
      final bytes1 = f1.readAsBytesSync();
      f1.writeAsBytesSync(f2.readAsBytesSync());
      f2.writeAsBytesSync(bytes1);
      final r = await b.engine.syncNow();
      expect(r.unreadable, 2);
      expect(b.store.query(RecordType.host), isEmpty);
      f2.writeAsBytesSync(f2.readAsBytesSync().sublist(0, 5)); // truncated
      f1.writeAsBytesSync(f2.readAsBytesSync());
      await a.engine.syncNow();
      expect((await b.engine.syncNow()).unreadable, 2);
    });
  });

  group('tombstones', () {
    test('collected after 90 days, kept before', () async {
      final (a, b) = await pair();
      await a.host('h1', 'x');
      await a.host('h2', 'y');
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.store.delete('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();

      now += 89 * _day;
      var r = await a.engine.syncNow();
      expect(r.purged, 0);
      expect(File(p.join(recordsDir().path, 'h1.bin')).existsSync(), isTrue);

      now += 2 * _day;
      r = await a.engine.syncNow();
      expect(r.purged, 1);
      expect(File(p.join(recordsDir().path, 'h1.bin')).existsSync(), isFalse);
      expect(a.store.get('h1'), isNull);
      expect(File(p.join(recordsDir().path, 'h2.bin')).existsSync(), isTrue);

      // b drops it locally too once the remote file is gone, and does not
      // re-upload it.
      r = await b.engine.syncNow();
      expect(r.purged, 1);
      expect(File(p.join(recordsDir().path, 'h1.bin')).existsSync(), isFalse);
    });

    test('a live record is never collected', () async {
      final (a, _) = await pair();
      await a.host('h1', 'x');
      await a.engine.syncNow();
      now += 200 * _day;
      final r = await a.engine.syncNow();
      expect(r.purged, 0);
      expect(a.label('h1'), 'x');
    });
  });

  group('passphrase change', () {
    test('re-seals everything; other devices must join again', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.store.delete('h1');
      await a.host('h2', 'stage');
      await a.engine.syncNow();
      await b.engine.syncNow();

      await a.engine.changePassphrase(
        'correct horse battery',
        'new passphrase 123',
      );
      expect(recordsDir().existsSync(), isFalse); // old generation removed
      expect(recordsDir('records-g2').listSync(), hasLength(2));
      expect(a.engine.pendingCount, 0);
      await a.host('h3', 'after');
      await a.engine.syncNow();

      await expectLater(
        b.engine.syncNow(),
        throwsA(isA<PassphraseChangedException>()),
      );
      expect(b.engine.state.needsPassphrase, isTrue);
      await expectLater(
        b.engine.joinVault('correct horse battery'),
        throwsA(isA<WrongPassphraseException>()),
      );
      await b.engine.joinVault('new passphrase 123');
      expect(b.engine.state.needsPassphrase, isFalse);
      expect(b.label('h3'), 'after');
      expect(b.label('h2'), 'stage');
      expect(b.store.get('h1')!.deleted, isTrue);
    });

    test('wrong current passphrase changes nothing', () async {
      final (a, _) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      final before = vaultFile().readAsStringSync();
      await expectLater(
        a.engine.changePassphrase('not the passphrase', 'new passphrase 123'),
        throwsA(isA<WrongPassphraseException>()),
      );
      expect(vaultFile().readAsStringSync(), before);
    });

    test('interrupted before the header swap leaves the old vault valid',
        () async {
      final (a, b) = await pair();
      for (var i = 0; i < 3; i++) {
        await a.host('h$i', 'v$i');
      }
      await a.engine.syncNow();
      final before = vaultFile().readAsStringSync();
      rclone.failCopyAfterFiles = 1; // fails while uploading the new dir
      await expectLater(
        a.engine.changePassphrase('correct horse battery', 'new passphrase 123'),
        throwsA(isA<SyncException>()),
      );
      expect(vaultFile().readAsStringSync(), before);
      expect(recordsDir().listSync(), hasLength(3));
      // The old passphrase still works everywhere.
      await b.host('h9', 'still-works');
      await b.engine.syncNow();
      await a.engine.syncNow();
      expect(a.label('h9'), 'still-works');
      // And a retry succeeds.
      await a.engine.changePassphrase(
        'correct horse battery',
        'new passphrase 123',
      );
      expect(recordsDir('records-g2').listSync(), hasLength(4));
    });
  });

  group('backup', () {
    test('export then import merges into another device', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.store.delete('h1');
      await a.host('h2', 'stage');
      final file = await a.engine.buildBackup();
      expect(utf8.decode(file), startsWith('TERMIUX-TVAULT-1\n'));
      expect(utf8.decode(file), isNot(contains('stage')));

      final n = await b.engine.importBackup(file);
      expect(n, 2);
      expect(b.label('h2'), 'stage');
      expect(b.store.get('h1')!.deleted, isTrue);
      // Import pushed to the remote.
      expect(File(p.join(recordsDir().path, 'h2.bin')).existsSync(), isTrue);
    });

    test('remote export lists and re-imports', () async {
      final (a, b) = await pair();
      await a.host('h2', 'stage');
      final path = await a.engine.exportBackupToRemote();
      expect(path, endsWith('.tvault'));
      final names = await b.engine.listRemoteBackups();
      expect(names, hasLength(1));
      expect(await b.engine.importRemoteBackup(names.single), 1);
    });

    test('a backup from another vault needs its passphrase', () async {
      final (a, _) = await pair();
      await a.host('h2', 'stage');
      final file = await a.engine.buildBackup();

      // A second, unrelated vault elsewhere.
      final other = Directory(p.join(tmp.path, 'remote2'))..createSync();
      final rc2 = FakeRclone(other);
      final c = await SyncDevice.create(
        'c',
        rc2,
        tmp,
        clock: () => now,
        config: _cfg,
      );
      await c.engine.createVault('different vault phrase');
      await expectLater(
        c.engine.importBackup(file),
        throwsA(isA<BackupPassphraseRequired>()),
      );
      await expectLater(
        c.engine.importBackup(file, passphrase: 'wrong wrong wrong'),
        throwsA(isA<WrongPassphraseException>()),
      );
      expect(
        await c.engine.importBackup(file, passphrase: 'correct horse battery'),
        1,
      );
      expect(c.label('h2'), 'stage');
    });

    test('garbage is rejected', () async {
      final (a, _) = await pair();
      await expectLater(
        a.engine.importBackup(utf8.encode('hello') as dynamic),
        throwsA(isA<SyncException>()),
      );
    });
  });
}

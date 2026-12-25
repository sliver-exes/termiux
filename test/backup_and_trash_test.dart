import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';

import 'support/sync_device.dart';

const _cfg = SyncConfig(remote: 'fake', folder: 'sync');
const _day = 24 * 60 * 60 * 1000;
const _pass = 'correct horse battery';

void main() {
  late Directory tmp;
  late Directory remoteRoot;
  late FakeRclone rclone;
  late int now;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_bk_');
    remoteRoot = Directory(p.join(tmp.path, 'remote'))..createSync();
    rclone = FakeRclone(remoteRoot);
    now = 10 * _day;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<SyncDevice> device(
    String name, {
    bool remote = true,
    FakeRclone? rc,
  }) => SyncDevice.create(
    name,
    rc ?? rclone,
    tmp,
    clock: () => now,
    config: remote ? _cfg : null,
  );

  Future<(SyncDevice, SyncDevice)> pair() async {
    final a = await device('a');
    final b = await device('b');
    await a.engine.createVault(_pass);
    await b.engine.joinVault(_pass);
    return (a, b);
  }

  Directory localBackups(SyncDevice d) =>
      Directory(p.join(d.dir.path, 'backups'));
  Directory cloudBackups() =>
      Directory(p.join(remoteRoot.path, 'sync', 'termiux', 'backups'));
  Directory recordsDir([String dir = 'records']) =>
      Directory(p.join(remoteRoot.path, 'sync', 'termiux', dir));

  List<String> names(Directory d) => d.existsSync()
      ? (d.listSync().map((e) => p.basename(e.path)).toList()..sort())
      : [];

  group('Recently deleted', () {
    test(
      'a delete keeps the data; restore propagates to other devices',
      () async {
        final (a, b) = await pair();
        await a.host('h1', 'prod-db');
        await a.engine.syncNow();
        await b.engine.syncNow();
        now += 1000;
        await a.store.delete('h1');
        await a.engine.syncNow();
        await b.engine.syncNow();
        final trashed = b.store.trash().single;
        expect(trashed.data['label'], 'prod-db');
        expect(trashed.deviceId, 'dev-a'); // who deleted it

        now += 1000;
        await b.store.restore('h1');
        await b.engine.syncNow();
        await a.engine.syncNow();
        expect(a.label('h1'), 'prod-db');
        expect(a.store.get('h1')!.deleted, isFalse);
        expect(a.store.trash(), isEmpty);
      },
    );

    test('delete forever propagates as a purged tombstone', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod-db');
      await a.store.delete('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.store.trash(), hasLength(1));
      now += 1000;
      await a.store.purgeForever('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.store.trash(), isEmpty);
      expect(b.store.get('h1')!.deleted, isTrue);
      expect(b.store.get('h1')!.data, isEmpty);
      expect(await b.store.restore('h1'), isNull);
    });
  });

  group('mass-delete guard', () {
    Future<(SyncDevice, SyncDevice)> eight() async {
      final (a, b) = await pair();
      for (var i = 0; i < 8; i++) {
        await a.host('h$i', 'host $i');
      }
      await a.engine.syncNow();
      await b.engine.syncNow();
      now += 1000;
      return (a, b);
    }

    test(
      'pauses on many deletions; Keep mine restores them everywhere',
      () async {
        final (a, b) = await eight();
        for (var i = 0; i < 6; i++) {
          await a.store.delete('h$i');
        }
        await a.engine.syncNow();
        await b.engine.syncNow();
        expect(b.engine.state.heldDeletes, 6);
        expect(b.engine.state.heldBy, ['dev-a']);
        expect(b.store.query(RecordType.host), hasLength(8)); // nothing applied
        // The rest of the sync still ran: a new record from b went up.
        await b.host('new', 'fresh');
        await b.engine.syncNow();
        expect(b.engine.state.heldDeletes, 6);

        expect(await b.engine.keepMine(), 6);
        expect(b.engine.held, isNull);
        await a.engine.syncNow();
        expect(a.store.query(RecordType.host), hasLength(9));
        expect(a.store.trash(), isEmpty);
      },
    );

    test('Apply accepts the deletions', () async {
      final (a, b) = await eight();
      for (var i = 0; i < 6; i++) {
        await a.store.delete('h$i');
      }
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(await b.engine.applyHeld(), 6);
      expect(b.store.query(RecordType.host), hasLength(2));
      expect(b.engine.state.heldDeletes, 0);
      expect(b.store.trash(), hasLength(6)); // still restorable
      final again = await b.engine.syncNow();
      expect(again.pulled, 0);
    });

    test('by ratio: 3 of 8 is held, 2 of 8 and 1 are not', () async {
      final (a, b) = await eight();
      await a.store.delete('h0');
      await a.store.delete('h1');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.engine.held, isNull);
      expect(b.store.query(RecordType.host), hasLength(6));
      await a.store.delete('h2');
      await a.store.delete('h3');
      await a.store.delete('h4');
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(b.engine.state.heldDeletes, 3);
    });

    test('a replace import that deletes many needs confirmation', () async {
      final (a, _) = await pair();
      for (var i = 0; i < 10; i++) {
        await a.host('h$i', 'host $i');
      }
      final small = await device('small', remote: false);
      await small.host('only', 'x');
      await small.backup.setBackupPassword('local backup pw');
      await a.backup.setBackupPassword('local backup pw');
      final bytes = await a.backup.build();
      // Make a backup that has just 2 records, then replace 10 with it.
      for (var i = 2; i < 10; i++) {
        await a.store.delete('h$i');
      }
      final two = await a.backup.build();
      for (var i = 2; i < 10; i++) {
        await a.store.restore('h$i');
      }
      expect(bytes, isNot(equals(two)));
      await expectLater(
        a.backup.importBackup(two, replace: true),
        throwsA(isA<MassDeleteException>().having((e) => e.count, 'count', 8)),
      );
      expect(a.store.query(RecordType.host), hasLength(10)); // untouched
      final r = await a.backup.importBackup(
        two,
        replace: true,
        confirmedMassDelete: true,
      );
      expect(r.deleted, 8);
      expect(a.store.query(RecordType.host), hasLength(2));
      expect(a.store.trash(), hasLength(8));
    });
  });

  group('automatic backups', () {
    test(
      'rotation keeps the last N automatic backups, never manual ones',
      () async {
        final (a, _) = await pair();
        await a.backup.update((s) => s.keep = 3);
        await a.host('h1', 'x');
        await a.backup.runNow(manual: true);
        for (var i = 0; i < 5; i++) {
          now += 1000;
          await a.backup.runNow();
        }
        for (final dir in [localBackups(a), cloudBackups()]) {
          final all = names(dir);
          expect(all.where((n) => n.startsWith('termiux-auto-')), hasLength(3));
          expect(
            all.where((n) => n.startsWith('termiux-backup-')),
            hasLength(1),
          );
        }
        // The three kept are the newest.
        final auto = names(
          localBackups(a),
        ).where((n) => n.contains('auto')).toList();
        expect(auto.first.compareTo(auto.last) < 0, isTrue);
        expect(auto.first, contains('1970-01-11-000003'));
      },
    );

    test('two backups in the same second never overwrite each other', () async {
      final (a, _) = await pair();
      await a.backup.runNow();
      await a.backup.runNow();
      expect(names(localBackups(a)), hasLength(2));
      expect(names(cloudBackups()), hasLength(2));
    });

    test('listing reads only the head of each cloud backup', () async {
      final a = await device('a');
      await a.engine.createVault(_pass);
      await a.host('h1', 'x');
      await a.backup.runNow();
      now += 1000;
      await a.backup.runNow();
      for (final f in localBackups(a).listSync()) {
        f.deleteSync();
      }
      rclone.log.clear();

      final listed = await a.backup.list();

      expect(listed.where((i) => i.source == BackupSource.cloud), hasLength(2));
      expect(listed.first.header.count, 1);
      final cats = rclone.log.where((c) => c.first == 'cat');
      expect(cats, hasLength(2));
      expect(cats.every((c) => c.contains('--count')), isTrue);
    });

    test('schedule: due at start, then daily or weekly', () async {
      final (a, _) = await pair();
      expect(await a.backup.runIfDue(), isNotNull); // default daily
      expect(await a.backup.runIfDue(), isNull); // not due again
      now += _day + 1;
      expect(await a.backup.runIfDue(), isNotNull);
      await a.backup.update((s) => s.schedule = BackupSchedule.weekly);
      now += 2 * _day;
      expect(await a.backup.runIfDue(), isNull);
      now += 6 * _day;
      expect(await a.backup.runIfDue(), isNotNull);
      await a.backup.update((s) => s.schedule = BackupSchedule.off);
      now += 30 * _day;
      expect(await a.backup.runIfDue(), isNull);
    });

    test('header lists counts, time and device without decrypting', () async {
      final (a, _) = await pair();
      await a.host('h1', 'one');
      await a.host('h2', 'two');
      await a.store.upsert(RecordType.snippet, {'label': 's'});
      await a.store.delete('h2');
      await a.backup.runNow();
      final info = (await a.backup.list()).first;
      expect(info.header.counts, {'host': 1, 'snippet': 1});
      expect(info.header.deleted, 1);
      expect(info.header.createdAt, now);
      expect(info.header.device, isNotEmpty);
      expect(info.header.keyKind, 'vault');
    });

    test('local-only: needs a backup password, never touches rclone', () async {
      final a = await device('a', remote: false);
      await a.host('h1', 'secret-label');
      expect(await a.backup.runIfDue(), isNull); // no key: nothing written
      expect(a.backup.settings.lastError, contains('backup password'));
      expect(localBackups(a).existsSync(), isFalse);

      await a.backup.setBackupPassword('local backup pw');
      final r = await a.backup.runIfDue();
      expect(r!.cloudPath, isNull);
      expect(r.localPath, isNotNull);
      expect(rclone.log, isEmpty);
      expect(a.engine.state.phase.name, 'disabled');
      expect(
        File(r.localPath!).readAsStringSync(),
        isNot(contains('secret-label')),
      );
      expect((await a.backup.list()).single.header.keyKind, 'password');
    });
  });

  group('encrypted round trip', () {
    test('with the vault key: same vault opens, another vault needs the '
        'passphrase', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.store.delete('h1');
      await a.host('h2', 'stage');
      final bytes = (await a.backup.build());
      expect(utf8.decode(bytes), isNot(contains('stage')));

      expect((await b.backup.importBackup(bytes)).applied, 2);
      expect(b.label('h2'), 'stage');
      expect(b.store.trash().single.data['label'], 'prod');

      final other = Directory(p.join(tmp.path, 'remote2'))..createSync();
      final c = await device('c', rc: FakeRclone(other));
      await c.engine.createVault('different vault phrase');
      await expectLater(
        c.backup.importBackup(bytes),
        throwsA(isA<BackupPassphraseRequired>()),
      );
      await expectLater(
        c.backup.importBackup(bytes, passphrase: 'wrong wrong wrong'),
        throwsA(isA<WrongPassphraseException>()),
      );
      expect(
        (await c.backup.importBackup(bytes, passphrase: _pass)).applied,
        2,
      );
    });

    test('with a backup password, on a device that has none', () async {
      final a = await device('a', remote: false);
      await a.host('h1', 'secret-label');
      await a.backup.setBackupPassword('local backup pw');
      final bytes = await a.backup.build();

      final fresh = await device('fresh', remote: false);
      await expectLater(
        fresh.backup.importBackup(bytes),
        throwsA(isA<BackupPassphraseRequired>()),
      );
      await expectLater(
        fresh.backup.importBackup(bytes, passphrase: 'nope nope nope'),
        throwsA(isA<WrongPassphraseException>()),
      );
      final r = await fresh.backup.importBackup(
        bytes,
        passphrase: 'local backup pw',
      );
      expect(r.applied, 1);
      expect(fresh.label('h1'), 'secret-label');
    });

    test('garbage is rejected', () async {
      final a = await device('a', remote: false);
      await expectLater(
        a.backup.importBackup(Uint8List.fromList(utf8.encode('hello'))),
        throwsA(isA<SyncException>()),
      );
    });
  });

  group('merge vs replace', () {
    Future<(SyncDevice, Uint8List)> setup() async {
      final a = await device('a', remote: false);
      await a.backup.setBackupPassword('local backup pw');
      await a.host('x', 'x-old');
      await a.host('z', 'z-only-in-backup');
      final bytes = await a.backup.build();
      now += 1000;
      await a.host('x', 'x-new');
      await a.host('y', 'y-only-local');
      await a.store.delete('z');
      await a.store.purgeForever('z'); // gone for good, data erased
      return (a, bytes);
    }

    test('merge: newest wins, nothing is lost', () async {
      final (a, bytes) = await setup();
      final r = await a.backup.importBackup(bytes);
      expect(r.deleted, 0);
      expect(a.label('x'), 'x-new');
      expect(a.label('y'), 'y-only-local');
      // The purged tombstone is newer than the backup's live copy.
      expect(a.store.get('z')!.deleted, isTrue);
    });

    test(
      'replace: matches the backup, extras go to Recently deleted',
      () async {
        final (a, bytes) = await setup();
        final r = await a.backup.importBackup(bytes, replace: true);
        expect(r.deleted, 1);
        expect(a.label('x'), 'x-old');
        expect(a.label('z'), 'z-only-in-backup');
        expect(a.store.get('y')!.deleted, isTrue);
        expect(a.store.trash().single.data['label'], 'y-only-local');
      },
    );
  });

  group('old generation retention', () {
    test('kept 30 days after a passphrase change, then collected; a backup '
        'runs first', () async {
      final (a, b) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      expect(names(localBackups(a)), isEmpty);

      await a.engine.changePassphrase(_pass, 'new passphrase 123');
      expect(names(localBackups(a)).single, startsWith('termiux-auto-'));
      expect(recordsDir().existsSync(), isTrue);

      now += 29 * _day;
      await a.engine.syncNow();
      expect(recordsDir().existsSync(), isTrue);

      now += 2 * _day;
      await a.engine.syncNow();
      expect(recordsDir().existsSync(), isFalse);
      final header =
          jsonDecode(
                File(
                  p.join(remoteRoot.path, 'sync', 'termiux', 'vault.json'),
                ).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(header['retired'], isEmpty);
      // The new vault is intact and others can still join it.
      await b.engine.joinVault('new passphrase 123');
      expect(b.label('h1'), 'prod');
    });

    test('a failing backup stops the passphrase change', () async {
      final (a, _) = await pair();
      await a.host('h1', 'prod');
      await a.engine.syncNow();
      await a.backup.update((s) {
        s.localEnabled = false;
        s.cloudEnabled = true;
      });
      rclone.offline = true;
      await expectLater(
        a.engine.changePassphrase(_pass, 'new passphrase 123'),
        throwsA(isA<SyncException>()),
      );
      rclone.offline = false;
      expect(recordsDir().existsSync(), isTrue);
      expect(recordsDir('records-g2').existsSync(), isFalse);
      expect(a.engine.isConfigured, isTrue);
    });
  });

  test('overlapping settings saves all finish and the last one wins', () async {
    final store = BackupSettingsStore(File(p.join(tmp.path, 'settings.json')));
    await Future.wait([
      for (var i = 1; i <= 20; i++) store.save(BackupSettings()..keep = i),
    ]);
    expect((await store.load()).keep, 20);
  });
}

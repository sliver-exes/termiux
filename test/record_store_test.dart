import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';

/// Counts how many times the store file is sealed, i.e. written.
class _CountingCrypto implements VaultCrypto {
  final _inner = DartVaultCrypto(pbkdf2Iterations: 1);
  int seals = 0;

  @override
  String get kdf => _inner.kdf;

  @override
  Future<Uint8List> randomBytes(int length) => _inner.randomBytes(length);

  @override
  Future<Uint8List> seal(Uint8List key, Uint8List plain, {Uint8List? aad}) {
    seals++;
    return _inner.seal(key, plain, aad: aad);
  }

  @override
  Future<Uint8List> open(Uint8List key, Uint8List sealed, {Uint8List? aad}) =>
      _inner.open(key, sealed, aad: aad);

  @override
  Future<Uint8List> deriveKey(String passphrase, Uint8List salt) =>
      _inner.deriveKey(passphrase, salt);
}

void main() {
  late Directory dir;
  late File file;
  late MemorySecretStore secrets;
  var now = 1000;

  RecordStore make() =>
      RecordStore(file: file, secrets: secrets, clock: () => now);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('termiux_store_');
    file = File('${dir.path}/s.store');
    secrets = MemorySecretStore();
    now = 1000;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('upsert stamps id, time and device, and queries by type', () async {
    final s = make();
    await s.open();
    final a = await s.upsert(RecordType.host, {'label': 'a'});
    await s.upsert(RecordType.snippet, {'label': 's'});
    expect(a.id, hasLength(36));
    expect(a.updatedAt, 1000);
    expect(a.deviceId, s.deviceId);
    expect(s.query(RecordType.host).map((r) => r.data['label']), ['a']);
    expect(s.query(RecordType.snippet), hasLength(1));
    expect(s.query(RecordType.group), isEmpty);
  });

  test('update keeps the id and always moves updatedAt forward', () async {
    final s = make();
    await s.open();
    final a = await s.upsert(RecordType.host, {'label': 'a'});
    final b = await s.upsert(RecordType.host, {'label': 'b'}, id: a.id);
    expect(b.id, a.id);
    expect(b.updatedAt, greaterThan(a.updatedAt)); // same clock tick
    expect(s.query(RecordType.host).single.data['label'], 'b');
  });

  test('delete leaves a tombstone, hidden from query', () async {
    final s = make();
    await s.open();
    final a = await s.upsert(RecordType.host, {'label': 'a'});
    now = 2000;
    await s.delete(a.id);
    expect(s.query(RecordType.host), isEmpty);
    final t = s.query(RecordType.host, includeDeleted: true).single;
    expect(t.deleted, isTrue);
    expect(t.updatedAt, 2000);
    expect(t.data, {'label': 'a'}); // kept for Recently Deleted
    expect(s.all().single.id, a.id);
    expect(s.trash().single.id, a.id);
  });

  test(
    'restore is newer than the tombstone; purgeForever clears data',
    () async {
      final s = make();
      await s.open();
      final a = await s.upsert(RecordType.host, {'label': 'a'});
      final b = await s.upsert(RecordType.host, {'label': 'b'});
      now = 2000;
      await s.delete(a.id);
      await s.delete(b.id);
      now = 1500; // clock behind: stamps still increase
      final back = await s.restore(a.id);
      expect(back!.deleted, isFalse);
      expect(back.updatedAt, greaterThan(2000));
      expect(s.query(RecordType.host).single.data['label'], 'a');
      await s.purgeForever(b.id);
      expect(s.get(b.id)!.deleted, isTrue);
      expect(s.get(b.id)!.data, isEmpty);
      expect(s.trash(), isEmpty);
      expect(await s.restore(b.id), isNull);
    },
  );

  test('persists across reopen and the file is encrypted', () async {
    final s = make();
    await s.open();
    await s.upsert(RecordType.host, {'label': 'secret-label-xyz'});
    final id = s.deviceId;

    final raw = file.readAsBytesSync();
    expect(String.fromCharCodes(raw).contains('secret-label-xyz'), isFalse);
    expect(String.fromCharCodes(raw.take(4)), 'TMX1');

    final again = make();
    await again.open();
    expect(again.deviceId, id);
    expect(
      again.query(RecordType.host).single.data['label'],
      'secret-label-xyz',
    );
  });

  test('wrong key or tampered file fails instead of returning data', () async {
    final s = make();
    await s.open();
    await s.upsert(RecordType.host, {'label': 'a'});

    final other = RecordStore(file: file, secrets: MemorySecretStore());
    await expectLater(other.open(), throwsA(isA<StoreKeyMissing>()));

    final bytes = file.readAsBytesSync()..[20] ^= 0xff;
    file.writeAsBytesSync(bytes);
    await expectLater(make().open(), throwsA(anything));
  });

  test('write leaves no temp file and survives a stale one', () async {
    File('${file.path}.tmp').writeAsStringSync('junk');
    final s = make();
    await s.open();
    await s.upsert(RecordType.host, {'label': 'a'});
    expect(File('${file.path}.tmp').existsSync(), isFalse);
    expect(file.existsSync(), isTrue);
  });

  test('deviceId is stable per install and differs between installs', () async {
    final a = make();
    await a.open();
    final b = make();
    await b.open();
    expect(b.deviceId, a.deviceId);
    final c = RecordStore(
      file: File('${dir.path}/c.store'),
      secrets: MemorySecretStore(),
    );
    await c.open();
    expect(c.deviceId, isNot(a.deviceId));
  });

  test('change stream reports upserts and deletes, filtered by type', () async {
    final s = make();
    await s.open();
    final all = <RecordChange>[];
    final hosts = <RecordChange>[];
    s.changes().listen(all.add);
    s.changes(type: RecordType.host).listen(hosts.add);
    final h = await s.upsert(RecordType.host, {'label': 'a'});
    await s.upsert(RecordType.snippet, {'label': 's'});
    await s.delete(h.id);
    await Future<void>.delayed(Duration.zero);
    expect(all, hasLength(3));
    expect(hosts.map((c) => c.record.deleted), [false, true]);
    expect(all.every((c) => !c.fromSync), isTrue);
  });

  test('merge: last writer wins, ties go to the higher deviceId', () async {
    final s = make();
    await s.open();
    final mine = await s.upsert(RecordType.host, {'label': 'mine'}); // t=1000
    SyncRecord remote(int t, String dev, String label, {bool del = false}) =>
        SyncRecord(
          id: mine.id,
          type: RecordType.host,
          updatedAt: t,
          deviceId: dev,
          deleted: del,
          data: {'label': label},
        );

    expect(await s.merge([remote(999, 'zzz', 'old')]), isEmpty);
    expect(s.get(mine.id)!.data['label'], 'mine');

    final tie = remote(1000, 'zzzz-high', 'tie');
    expect(tie.deviceId.compareTo(s.deviceId) > 0, isTrue);
    expect(await s.merge([tie]), hasLength(1));

    final events = <RecordChange>[];
    s.changes().listen(events.add);
    await s.merge([remote(5000, 'a', 'new')]);
    await s.merge([remote(6000, 'a', '', del: true)]);
    await s.merge([
      const SyncRecord(
        id: 'brand-new',
        type: RecordType.group,
        updatedAt: 1,
        deviceId: 'a',
        data: {'name': 'g'},
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(s.query(RecordType.host), isEmpty);
    expect(s.get('brand-new'), isNotNull);
    expect(events.every((e) => e.fromSync), isTrue);
    expect(events, hasLength(3));
  });

  test('concurrent upserts all land on disk', () async {
    final s = make();
    await s.open();
    await Future.wait([
      for (var i = 0; i < 20; i++) s.upsert(RecordType.host, {'label': '$i'}),
    ]);
    final again = make();
    await again.open();
    expect(again.query(RecordType.host), hasLength(20));
  });

  test('a failed write rolls the record back and emits nothing', () async {
    final s = make();
    await s.open();
    final kept = await s.upsert(RecordType.host, {'label': 'kept'});
    final events = <RecordChange>[];
    s.changes().listen(events.add);
    // A directory in place of the store file makes the final rename fail.
    file.deleteSync();
    Directory(file.path).createSync();

    await expectLater(
      s.upsert(RecordType.host, {'label': 'new'}, id: 'n1'),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      s.upsert(RecordType.host, {'label': 'changed'}, id: kept.id),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      s.merge([
        const SyncRecord(
          id: 'm1',
          type: RecordType.host,
          updatedAt: 5000,
          deviceId: 'other',
          data: {'label': 'm'},
        ),
      ]),
      throwsA(isA<FileSystemException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(s.get('n1'), isNull);
    expect(s.get('m1'), isNull);
    expect(s.get(kept.id)!.data['label'], 'kept');
    expect(events, isEmpty);
  });

  test('using the store before open throws', () {
    expect(
      () => make().upsert(RecordType.host, {}),
      throwsA(isA<StateError>()),
    );
  });

  test('missing key with an existing store file throws and writes nothing', () async {
    final first = make();
    await first.open();
    await first.upsert(RecordType.host, {'label': 'a'});
    final before = file.readAsBytesSync();

    final lostKey = MemorySecretStore(); // the key did not survive
    final s = RecordStore(file: file, secrets: lostKey, clock: () => now);
    await expectLater(s.open(), throwsA(isA<StoreKeyMissing>()));
    expect(file.readAsBytesSync(), before);
    expect(lostKey.values, isEmpty); // no new key was written either
  });

  test('setAside keeps the old file and frees the path for a fresh store', () async {
    final first = make();
    await first.open();
    await first.upsert(RecordType.host, {'label': 'a'});
    final before = file.readAsBytesSync();

    final lost = await RecordStore.setAside(file, now: 42);
    expect(lost.path, '${file.path}.lost-42');
    expect(lost.readAsBytesSync(), before);
    expect(file.existsSync(), isFalse);

    final fresh = RecordStore(file: file, secrets: MemorySecretStore());
    await fresh.open();
    expect(fresh.all(), isEmpty);
  });

  test('upsertAll and deleteAll write the file once and emit per record', () async {
    final crypto = _CountingCrypto();
    final s = RecordStore(
      file: file,
      secrets: secrets,
      crypto: crypto,
      clock: () => now,
    );
    await s.open();
    final events = <RecordChange>[];
    s.changes().listen(events.add);

    final saved = await s.upsertAll([
      const RecordDraft(RecordType.host, {'label': 'a'}),
      const RecordDraft(RecordType.host, {'label': 'b'}),
      const RecordDraft(RecordType.snippet, {'label': 'c'}, id: 'fixed'),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(crypto.seals, 1);
    expect(saved.map((r) => r.id).toSet(), hasLength(3));
    expect(saved.last.id, 'fixed');
    expect(events, hasLength(3));

    now = 2000;
    await s.deleteAll([saved[0].id, saved[1].id, 'unknown', saved[0].id]);
    await Future<void>.delayed(Duration.zero);
    expect(crypto.seals, 2);
    expect(s.query(RecordType.host), isEmpty);
    expect(events, hasLength(5));
    expect(events.skip(3).every((e) => e.record.deleted), isTrue);

    // A batch that changes nothing does not touch the disk.
    await s.deleteAll([saved[0].id]);
    await s.upsertAll(const []);
    expect(crypto.seals, 2);

    final reopened = RecordStore(
      file: file,
      secrets: secrets,
      crypto: crypto,
    );
    await reopened.open();
    expect(reopened.query(RecordType.snippet).single.id, 'fixed');
    expect(reopened.query(RecordType.host), isEmpty);
  });

  test('upsertAll with the same id twice keeps the later one, stamped after the first', () async {
    final s = make();
    await s.open();
    final out = await s.upsertAll([
      const RecordDraft(RecordType.host, {'label': 'one'}, id: 'x'),
      const RecordDraft(RecordType.host, {'label': 'two'}, id: 'x'),
    ]);
    expect(out[1].updatedAt, greaterThan(out[0].updatedAt));
    expect(s.get('x')!.data['label'], 'two');
  });

  test('SyncRecord JSON round trip', () {
    const r = SyncRecord(
      id: 'i',
      type: RecordType.knownhost,
      updatedAt: 7,
      deviceId: 'd',
      deleted: true,
      data: {'k': 1},
    );
    final back = SyncRecord.fromJson(r.toJson());
    expect(back, r);
    expect(back.data, {'k': 1});
  });
}

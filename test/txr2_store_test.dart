import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/sync/backup_service.dart';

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

  setUp(() {
    dir = Directory.systemTemp.createTempSync('termiux_txr2_');
    file = File('${dir.path}/s.store');
    secrets = MemorySecretStore();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  // Writes a store file holding the raw JSON [records], sealed with the key
  // the first store opened under [secrets].
  Future<void> writeRaw(List<Object?> records) async {
    final crypto = DartVaultCrypto(pbkdf2Iterations: 1);
    final key = base64Decode(secrets.values[RecordStore.keySecretName]!);
    final sealed = await crypto.seal(
      key,
      Uint8List.fromList(utf8.encode(jsonEncode({'v': 1, 'records': records}))),
    );
    file.writeAsBytesSync([0x54, 0x4d, 0x58, 0x31, ...sealed]);
  }

  test('unknown and malformed records survive load and the next write', () async {
    final first = RecordStore(file: file, secrets: secrets);
    await first.open();
    await first.flush();
    await writeRaw([
      {'id': 'h1', 'type': 'host', 'updatedAt': 1, 'deviceId': 'd', 'data': {'label': 'a'}},
      {'id': 'f1', 'type': 'futuretype', 'updatedAt': 2, 'deviceId': 'd', 'data': {'x': 1}},
      {'id': 'bad', 'type': 'host', 'deviceId': 'd'},
    ]);
    final s = RecordStore(file: file, secrets: secrets, writeDelay: Duration.zero);
    await s.open();
    expect(s.query(RecordType.host).map((r) => r.id), ['h1']);
    expect(s.get('f1')!.wireType, 'futuretype');

    await s.upsert(RecordType.host, {'label': 'b'}, id: 'h2');
    final again = RecordStore(file: file, secrets: secrets);
    await again.open();
    expect(again.get('f1')!.toJson()['type'], 'futuretype');
    expect(again.get('f1')!.data['x'], 1);
    expect(again.get('h2'), isNotNull);
    // The malformed entry is still in the file, unchanged.
    await again.upsert(RecordType.host, {'label': 'c'}, id: 'h3');
    final third = RecordStore(file: file, secrets: secrets);
    await third.open();
    expect(third.get('h3'), isNotNull);
  });

  test('applyAll upserts and tombstones in one write', () async {
    final crypto = _CountingCrypto();
    final s = RecordStore(
      file: file,
      secrets: secrets,
      crypto: crypto,
      writeDelay: Duration.zero,
    );
    await s.open();
    final a = await s.upsert(RecordType.host, {'label': 'a'});
    final before = crypto.seals;
    await s.applyAll(
      upserts: [const RecordDraft(RecordType.host, {'label': 'n'}, id: 'n1')],
      deletes: [a.id],
    );
    expect(crypto.seals, before + 1);
    expect(s.get(a.id)!.deleted, isTrue);
    expect(s.get('n1')!.deleted, isFalse);
  });

  test('saves inside the write window share one file write', () async {
    final crypto = _CountingCrypto();
    final s = RecordStore(file: file, secrets: secrets, crypto: crypto);
    await s.open();
    await Future.wait([
      for (var i = 0; i < 5; i++) s.upsert(RecordType.host, {'label': '$i'}),
    ]);
    expect(crypto.seals, 1);
    final back = RecordStore(file: file, secrets: secrets);
    await back.open();
    expect(back.query(RecordType.host), hasLength(5));
  });

  test('SyncRecord keeps the wire name of an unknown type', () {
    final r = SyncRecord.fromJson({
      'id': 'x',
      'type': 'newer',
      'updatedAt': 1,
      'deviceId': 'd',
    });
    expect(r.type, RecordType.unknown);
    expect(r.toJson()['type'], 'newer');
    expect(RecordType.tryFromName('newer'), isNull);
  });

  test('watch builds the typed list once per change for all listeners', () async {
    final s = RecordStore(file: file, secrets: secrets, writeDelay: Duration.zero);
    await s.open();
    var builds = 0;
    final repo = RecordRepository<Snippet>(s, RecordType.snippet, (r) {
      builds++;
      return Snippet.fromRecord(r);
    });
    final a = <int>[];
    final b = <int>[];
    final subA = repo.watch().listen((l) => a.add(l.length));
    final subB = repo.watch().listen((l) => b.add(l.length));
    await Future<void>.delayed(Duration.zero);
    expect(a, [0]);
    expect(b, [0]);
    await s.upsert(RecordType.snippet, {'name': 'x', 'command': 'ls'});
    await Future<void>.delayed(Duration.zero);
    expect(a.last, 1);
    expect(b.last, 1);
    // One record mapped once for the two listeners.
    expect(builds, 1);
    await subA.cancel();
    await subB.cancel();
  });

  test('a corrupt backup settings file is kept and reported', () async {
    final f = File('${dir.path}/backup_settings.json')..writeAsStringSync('{nope');
    final store = BackupSettingsStore(f);
    final s = await store.load();
    expect(s.pwSalt, isNull);
    expect(store.loadError, isNotNull);
    expect(f.existsSync(), isFalse);
    expect(
      dir.listSync().any((e) => e.path.endsWith('.corrupt')),
      isTrue,
    );
  });
}

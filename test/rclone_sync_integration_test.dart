@Tags(['rclone'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/sync_models.dart';

import 'support/sync_device.dart';

/// Two devices, one folder, real rclone (`:local:` remote). Skipped when no
/// rclone is installed (it is, in the CI/test container).
void main() async {
  final binary = await linuxRcloneLocator()();
  final skip = binary == null ? 'rclone is not installed' : null;

  late Directory tmp;
  late RcloneRunner rclone;
  late SyncDevice a;
  late SyncDevice b;
  var now = 5000000;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('termiux_rclone_');
    final conf = File(p.join(tmp.path, 'rclone.conf'))..writeAsStringSync('');
    rclone = RcloneRunner(configPath: conf.path);
    final folder = Directory(p.join(tmp.path, 'cloud'))..createSync();
    final cfg = SyncConfig(remote: ':local', folder: folder.path);
    int clock() => now;
    a = await SyncDevice.create('a', rclone, tmp, clock: clock, config: cfg);
    b = await SyncDevice.create('b', rclone, tmp, clock: clock, config: cfg);
    await a.engine.createVault('correct horse battery');
    await b.engine.joinVault('correct horse battery');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('concurrent edits to different records both survive', () async {
    await a.host('h1', 'from-a');
    await b.host('h2', 'from-b');
    await a.engine.syncNow();
    await b.engine.syncNow();
    await a.engine.syncNow();
    for (final d in [a, b]) {
      expect(d.label('h1'), 'from-a');
      expect(d.label('h2'), 'from-b');
    }
  }, skip: skip);

  test('same record resolves by last writer wins', () async {
    await a.host('h1', 'v1');
    await a.engine.syncNow();
    await b.engine.syncNow();
    now += 10;
    await a.host('h1', 'a-edit');
    now += 10;
    await b.host('h1', 'b-edit');
    await a.engine.syncNow();
    await b.engine.syncNow();
    await a.engine.syncNow();
    expect(a.label('h1'), 'b-edit');
    expect(b.label('h1'), 'b-edit');
  }, skip: skip);

  test('a delete propagates', () async {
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
  }, skip: skip);

  test('many records move in batches; idempotent second run', () async {
    for (var i = 0; i < 60; i++) {
      await a.host('r$i', 'label $i');
    }
    final first = await a.engine.syncNow();
    expect(first.pushed, 60);
    final pulled = await b.engine.syncNow();
    expect(pulled.pulled, 60);
    final again = await b.engine.syncNow();
    expect([again.pulled, again.pushed], [0, 0]);
  }, skip: skip);

  test('wrong passphrase and passphrase change over real rclone', () async {
    final c = await SyncDevice.create(
      'c',
      rclone,
      tmp,
      clock: () => now,
      config: a.engine.config,
    );
    await expectLater(
      c.engine.joinVault('definitely wrong'),
      throwsA(isA<WrongPassphraseException>()),
    );
    await a.host('h1', 'prod');
    await a.engine.syncNow();
    await a.engine.changePassphrase(
      'correct horse battery',
      'new passphrase 9',
    );
    await expectLater(
      b.engine.syncNow(),
      throwsA(isA<PassphraseChangedException>()),
    );
    await b.engine.joinVault('new passphrase 9');
    expect(b.label('h1'), 'prod');
  }, skip: skip);

  test('backup to the remote and restore on another device', () async {
    await a.host('h1', 'prod');
    final r = await a.backup.runNow(manual: true);
    expect(r.cloudPath, contains('termiux-backup-'));
    final list = await b.backup.list();
    expect(list.where((i) => i.source.name == 'cloud'), hasLength(1));
    final bytes = await b.backup.read(list.first);
    expect((await b.backup.importBackup(bytes)).applied, 1);
    expect(b.label('h1'), 'prod');
  }, skip: skip);
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/sync_state_store.dart';

void main() {
  late Directory tmp;
  late File file;
  late SyncStateStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_state_');
    file = File(p.join(tmp.path, 'sync_state.json'));
    store = SyncStateStore(file: file, secrets: MemorySecretStore());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a missing file is a clean empty state', () async {
    final s = await store.load();
    expect(s.config, isNull);
    expect(s.lastError, isNull);
  });

  test('a saved state round-trips', () async {
    final s = SyncLocalState()
      ..config = const SyncConfig(remote: 'r', folder: 'f')
      ..vaultId = 'v';
    await store.save(s);
    final back = await store.load();
    expect(back.config?.remote, 'r');
    expect(back.vaultId, 'v');
    expect(back.lastError, isNull);
  });

  test('a damaged file is kept as .corrupt and reported', () async {
    file.writeAsStringSync('{"v":1,"config":');
    final s = await store.load();
    expect(s.config, isNull);
    expect(s.lastError, SyncStateStore.corruptMessage);
    expect(File(store.corruptPath).readAsStringSync(), '{"v":1,"config":');
  });
}

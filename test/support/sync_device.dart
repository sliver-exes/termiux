import 'dart:io';

import 'package:flutter/services.dart';

import 'package:path/path.dart' as p;

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/sync_state_store.dart';
import 'package:termiux/sync/vault_sync_engine.dart';

/// One simulated install: its own store, secrets, sync state and staging dir.
class SyncDevice {
  SyncDevice._(
    this.name,
    this.dir,
    this.store,
    this.engine,
    this.secrets,
    this.backup,
  );

  final String name;
  final Directory dir;
  final RecordStore store;
  final VaultSyncEngine engine;
  final MemorySecretStore secrets;
  final BackupService backup;

  /// deviceId is `dev-<name>`, so tests control the tie-break order.
  static Future<SyncDevice> create(
    String name,
    RcloneRunner rclone,
    Directory root, {
    required int Function() clock,
    SyncConfig? config,
    MethodChannel? mediaStore,
  }) async {
    final dir = Directory(p.join(root.path, name))..createSync(recursive: true);
    final secrets = MemorySecretStore()
      ..values[RecordStore.deviceIdSecretName] = 'dev-$name';
    final crypto = DartVaultCrypto(pbkdf2Iterations: 10);
    final store = RecordStore(
      file: File(p.join(dir.path, 'termiux.store')),
      secrets: secrets,
      crypto: crypto,
      clock: clock,
      writeDelay: Duration.zero,
    );
    await store.open();
    final engine = VaultSyncEngine(
      store: store,
      rclone: rclone,
      stateStore: SyncStateStore(
        file: File(p.join(dir.path, 'sync_state.json')),
        secrets: secrets,
      ),
      stagingDir: Directory(p.join(dir.path, 'staging')),
      crypto: crypto,
      clock: clock,
    );
    await engine.init();
    if (config != null) {
      await engine.setConfig(config);
    }
    final backup = BackupService(
      store: store,
      engine: engine,
      settingsStore: BackupSettingsStore(File(p.join(dir.path, 'backup.json'))),
      secrets: secrets,
      tempDir: Directory(p.join(dir.path, 'backup-tmp')),
      defaultLocalDir: () async => p.join(dir.path, 'backups'),
      crypto: crypto,
      clock: clock,
      useMediaStore: mediaStore != null,
      mediaStoreChannel: mediaStore,
      mediaStoreTemp: () async => Directory(p.join(dir.path, 'cache')),
    );
    await backup.init();
    return SyncDevice._(name, dir, store, engine, secrets, backup);
  }

  Future<SyncRecord> host(String id, String label) =>
      store.upsert(RecordType.host, {'label': label}, id: id);

  String? label(String id) => store.get(id)?.data['label'] as String?;
}

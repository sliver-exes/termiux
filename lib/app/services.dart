import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/crypto/rust_vault_crypto.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/session/services_reconnect_connector.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/credential_resolver.dart';
import 'package:termiux/ssh/rust_ssh_connector.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/sync_scheduler.dart';
import 'package:termiux/sync/sync_state_store.dart';
import 'package:termiux/sync/vault_sync_engine.dart';

/// Composition root: the one place that builds the long-lived objects.
/// Screens read them from [Services.instance]; tests build their own and
/// install them with [Services.forTest]. There is deliberately no DI
/// framework (PVE Manager uses plain singletons and ChangeNotifier too).
class Services {
  Services({
    required this.store,
    required this.rclone,
    this.ssh = const UnavailableSshConnector(),
    this.sync,
    this.backup,
    this.syncScheduler,
    Future<void>? ready,
  }) : ready = ready ?? Future<void>.value(),
       hosts = RecordRepository<Host>(store, RecordType.host, Host.fromRecord),
       groups = RecordRepository<HostGroup>(
         store,
         RecordType.group,
         HostGroup.fromRecord,
       ),
       identities = RecordRepository<Identity>(
         store,
         RecordType.identity,
         Identity.fromRecord,
       ),
       keys = RecordRepository<SshKey>(
         store,
         RecordType.sshkey,
         SshKey.fromRecord,
       ),
       snippets = RecordRepository<Snippet>(
         store,
         RecordType.snippet,
         Snippet.fromRecord,
       ),
       forwards = RecordRepository<PortForward>(
         store,
         RecordType.forward,
         PortForward.fromRecord,
       ),
       knownHosts = RecordRepository<KnownHost>(
         store,
         RecordType.knownhost,
         KnownHost.fromRecord,
       ),
       settings = RecordRepository<AppSetting>(
         store,
         RecordType.setting,
         AppSetting.fromRecord,
       ) {
    credentials = CredentialResolver(identities: identities, keys: keys);
  }

  static Services? _instance;
  static Services get instance =>
      _instance ?? (throw StateError('Services.init() was not awaited'));

  /// Builds and opens everything. Call once from `main` before `runApp`.
  ///
  /// When the store file exists but its key is gone, [onKeyMissing] decides
  /// what happens: the unreadable file is set aside (kept as `.lost-<time>`)
  /// and a fresh store is opened. Without it the [StoreKeyMissing] error
  /// propagates and nothing is written.
  static Future<Services> init({
    Future<void> Function(StoreKeyMissing lost)? onKeyMissing,
  }) async {
    // Native core and the app folder resolve in parallel.
    final (_, dir) = await (
      initRustCore(),
      getApplicationSupportDirectory(),
    ).wait;
    final crypto = RustVaultCrypto();
    final store = RecordStore(
      file: File(p.join(dir.path, 'termiux.store')),
      secrets: SecureStorageSecretStore(),
      crypto: crypto,
    );
    try {
      try {
        await store.open();
      } on FormatException {
        // Truncated or garbled file, or a key that is not valid base64.
        throw StoreKeyMissing(store.file);
      } on VaultCryptoException {
        // The file does not open with the stored key.
        throw StoreKeyMissing(store.file);
      }
    } on StoreKeyMissing catch (lost) {
      if (onKeyMissing == null) {
        rethrow;
      }
      await onKeyMissing(lost);
      await RecordStore.setAside(lost.file);
      await store.open();
    }
    final rclone = RcloneRunner(configPath: p.join(dir.path, 'rclone.conf'));
    final sync = VaultSyncEngine(
      store: store,
      rclone: rclone,
      stateStore: SyncStateStore(
        file: File(p.join(dir.path, 'sync_state.json')),
        secrets: SecureStorageSecretStore(),
      ),
      stagingDir: Directory(p.join(dir.path, 'sync-staging')),
      crypto: crypto,
    );
    final backup = BackupService(
      store: store,
      engine: sync,
      settingsStore: BackupSettingsStore(
        File(p.join(dir.path, 'backup_settings.json')),
      ),
      secrets: SecureStorageSecretStore(),
      tempDir: Directory(p.join(dir.path, 'backup-staging')),
      crypto: crypto,
    );
    // Sync and backup state load in the background; the first frame does not
    // wait for the secure-storage and file reads. Callers that need the
    // loaded state await [Services.ready].
    final ready = (sync.init(), backup.init()).wait.then<void>((_) {});
    final scheduler = SyncScheduler(engine: sync, store: store, backup: backup);
    // The start-up sync waits for the first frame and for the state: it must
    // not delay the frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(ready.then((_) => scheduler.start())),
    );
    final services = _instance = Services(
      store: store,
      rclone: rclone,
      sync: sync,
      backup: backup,
      syncScheduler: scheduler,
      ssh: const RustSshConnector(),
      ready: ready,
    );
    SessionManager.instance
      ..reconnectFactory = ((session) =>
          ServicesReconnectConnector(session, services))
      ..observeLifecycle()
      ..observeNetwork();
    return services;
  }

  /// Installs [services] as the global instance (widget tests).
  static void forTest(Services services) => _instance = services;

  final RecordStore store;
  final RcloneRunner rclone;
  final SshConnector ssh;

  /// Multi-device sync; null in tests that do not need it.
  final VaultSyncEngine? sync;
  final BackupService? backup;
  final SyncScheduler? syncScheduler;

  /// Completes when sync and backup state are loaded.
  final Future<void> ready;

  final RecordRepository<Host> hosts;
  final RecordRepository<HostGroup> groups;
  final RecordRepository<Identity> identities;
  final RecordRepository<SshKey> keys;
  final RecordRepository<Snippet> snippets;
  final RecordRepository<PortForward> forwards;
  final RecordRepository<KnownHost> knownHosts;
  final RecordRepository<AppSetting> settings;
  late final CredentialResolver credentials;
}

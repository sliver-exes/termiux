import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/ssh/credential_resolver.dart';
import 'package:termiux/ssh/ssh_connector.dart';

/// Composition root: the one place that builds the long-lived objects.
/// Screens read them from [Services.instance]; tests build their own and
/// install them with [Services.forTest]. There is deliberately no DI
/// framework (PVE Manager uses plain singletons and ChangeNotifier too).
class Services {
  Services({
    required this.store,
    required this.rclone,
    this.ssh = const UnavailableSshConnector(),
  }) : hosts = RecordRepository<Host>(store, RecordType.host, Host.fromRecord),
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
  static Future<Services> init() async {
    final dir = await getApplicationSupportDirectory();
    final store = RecordStore(
      file: File(p.join(dir.path, 'termiux.store')),
      secrets: SecureStorageSecretStore(),
    );
    await store.open();
    return _instance = Services(
      store: store,
      rclone: RcloneRunner(configPath: p.join(dir.path, 'rclone.conf')),
      // ssh: replaced by the Rust core's connector when it lands.
    );
  }

  /// Installs [services] as the global instance (widget tests).
  static void forTest(Services services) => _instance = services;

  final RecordStore store;
  final RcloneRunner rclone;
  final SshConnector ssh;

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

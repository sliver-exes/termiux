import 'package:termiux/data/models/record_model.dart';
import 'package:termiux/data/records/sync_record.dart';

class HostGroup extends RecordModel {
  const HostGroup({super.id = '', required this.name, this.parentId});
  final String name;
  final String? parentId;

  @override
  RecordType get type => RecordType.group;

  @override
  Map<String, Object?> toData() => {
    'name': name,
    if (parentId != null) 'parentId': parentId,
  };

  factory HostGroup.fromRecord(SyncRecord r) => HostGroup(
    id: r.id,
    name: r.data['name'] as String? ?? '',
    parentId: r.data['parentId'] as String?,
  );
}

/// A reusable login: username plus a password and/or an SSH key.
class Identity extends RecordModel {
  const Identity({
    super.id = '',
    required this.label,
    required this.username,
    this.password,
    this.sshKeyId,
  });
  final String label;
  final String username;
  final String? password;
  final String? sshKeyId;

  @override
  RecordType get type => RecordType.identity;

  @override
  Map<String, Object?> toData() => {
    'label': label,
    'username': username,
    if (password != null) 'password': password,
    if (sshKeyId != null) 'sshKeyId': sshKeyId,
  };

  factory Identity.fromRecord(SyncRecord r) => Identity(
    id: r.id,
    label: r.data['label'] as String? ?? '',
    username: r.data['username'] as String? ?? '',
    password: r.data['password'] as String?,
    sshKeyId: r.data['sshKeyId'] as String?,
  );
}

class SshKey extends RecordModel {
  const SshKey({
    super.id = '',
    required this.label,
    required this.privateKeyPem,
    this.publicKey,
    this.passphrase,
    this.algorithm,
  });
  final String label;
  final String privateKeyPem;
  final String? publicKey;
  final String? passphrase;

  /// For example `ed25519` or `rsa`.
  final String? algorithm;

  @override
  RecordType get type => RecordType.sshkey;

  @override
  Map<String, Object?> toData() => {
    'label': label,
    'privateKeyPem': privateKeyPem,
    if (publicKey != null) 'publicKey': publicKey,
    if (passphrase != null) 'passphrase': passphrase,
    if (algorithm != null) 'algorithm': algorithm,
  };

  factory SshKey.fromRecord(SyncRecord r) => SshKey(
    id: r.id,
    label: r.data['label'] as String? ?? '',
    privateKeyPem: r.data['privateKeyPem'] as String? ?? '',
    publicKey: r.data['publicKey'] as String?,
    passphrase: r.data['passphrase'] as String?,
    algorithm: r.data['algorithm'] as String?,
  );
}

class Snippet extends RecordModel {
  const Snippet({
    super.id = '',
    required this.label,
    required this.command,
    this.tags = const <String>[],
  });
  final String label;
  final String command;
  final List<String> tags;

  @override
  RecordType get type => RecordType.snippet;

  @override
  Map<String, Object?> toData() => {
    'label': label,
    'command': command,
    'tags': tags,
  };

  factory Snippet.fromRecord(SyncRecord r) => Snippet(
    id: r.id,
    label: r.data['label'] as String? ?? '',
    command: r.data['command'] as String? ?? '',
    tags: stringList(r.data['tags']),
  );
}

enum ForwardKind { local, remote, dynamic }

class PortForward extends RecordModel {
  const PortForward({
    super.id = '',
    required this.label,
    required this.hostId,
    this.kind = ForwardKind.local,
    this.bindHost = '127.0.0.1',
    required this.bindPort,
    this.destHost,
    this.destPort,
  });
  final String label;
  final String hostId;
  final ForwardKind kind;
  final String bindHost;
  final int bindPort;

  /// Unused for [ForwardKind.dynamic] (SOCKS).
  final String? destHost;
  final int? destPort;

  @override
  RecordType get type => RecordType.forward;

  @override
  Map<String, Object?> toData() => {
    'label': label,
    'hostId': hostId,
    'kind': kind.name,
    'bindHost': bindHost,
    'bindPort': bindPort,
    if (destHost != null) 'destHost': destHost,
    if (destPort != null) 'destPort': destPort,
  };

  factory PortForward.fromRecord(SyncRecord r) => PortForward(
    id: r.id,
    label: r.data['label'] as String? ?? '',
    hostId: r.data['hostId'] as String? ?? '',
    kind: ForwardKind.values.firstWhere(
      (k) => k.name == r.data['kind'],
      orElse: () => ForwardKind.local,
    ),
    bindHost: r.data['bindHost'] as String? ?? '127.0.0.1',
    bindPort: (r.data['bindPort'] as num?)?.toInt() ?? 0,
    destHost: r.data['destHost'] as String?,
    destPort: (r.data['destPort'] as num?)?.toInt(),
  );
}

/// A trusted host key (trust on first use). [hostPort] is `host:port`.
class KnownHost extends RecordModel {
  const KnownHost({
    super.id = '',
    required this.hostPort,
    required this.keyType,
    required this.fingerprint,
  });
  final String hostPort;
  final String keyType;

  /// OpenSSH style, `SHA256:<base64>`.
  final String fingerprint;

  @override
  RecordType get type => RecordType.knownhost;

  @override
  Map<String, Object?> toData() => {
    'hostPort': hostPort,
    'keyType': keyType,
    'fingerprint': fingerprint,
  };

  factory KnownHost.fromRecord(SyncRecord r) => KnownHost(
    id: r.id,
    hostPort: r.data['hostPort'] as String? ?? '',
    keyType: r.data['keyType'] as String? ?? '',
    fingerprint: r.data['fingerprint'] as String? ?? '',
  );
}

/// A synced app setting. Device-local look settings stay in
/// SharedPreferences; only values meant to follow the user live here.
class AppSetting extends RecordModel {
  const AppSetting({super.id = '', required this.key, this.value});
  final String key;
  final Object? value;

  @override
  RecordType get type => RecordType.setting;

  @override
  Map<String, Object?> toData() => {'key': key, 'value': value};

  factory AppSetting.fromRecord(SyncRecord r) => AppSetting(
    id: r.id,
    key: r.data['key'] as String? ?? '',
    value: r.data['value'],
  );
}

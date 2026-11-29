import 'package:termiux/data/models/record_model.dart';
import 'package:termiux/data/records/sync_record.dart';

enum AuthKind { identity, key, password }

/// How a host authenticates: through a saved identity, straight through an
/// SSH key, or with a password kept on the host itself (stored encrypted).
class AuthRef {
  const AuthRef.identity(String this.refId)
    : kind = AuthKind.identity,
      password = null;
  const AuthRef.key(String this.refId) : kind = AuthKind.key, password = null;
  const AuthRef.password(this.password)
    : kind = AuthKind.password,
      refId = null;

  final AuthKind kind;

  /// Identity id or SSH key id, for [AuthKind.identity] / [AuthKind.key].
  final String? refId;
  final String? password;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (refId != null) 'refId': refId,
    if (password != null) 'password': password,
  };

  static AuthRef? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final kind = AuthKind.values.firstWhere(
      (k) => k.name == json['kind'],
      orElse: () => AuthKind.password,
    );
    return switch (kind) {
      AuthKind.identity => AuthRef.identity(json['refId'] as String),
      AuthKind.key => AuthRef.key(json['refId'] as String),
      AuthKind.password => AuthRef.password(json['password'] as String?),
    };
  }
}

class Host extends RecordModel {
  const Host({
    super.id = '',
    required this.label,
    required this.address,
    this.port = 22,
    this.username = '',
    this.auth,
    this.groupId,
    this.tags = const <String>[],
    this.jumpHostId,
    this.osId,
    this.prettyName,
    this.keepAlive = const Duration(seconds: 30),
    this.startupSnippetId,
  });

  final String label;
  final String address;
  final int port;
  final String username;
  final AuthRef? auth;
  final String? groupId;
  final List<String> tags;

  /// Another host to tunnel through (ProxyJump). Wired up in P1.
  final String? jumpHostId;

  /// Detected OS key (for example `ubuntu`), set after the first login.
  final String? osId;

  /// Detected OS name for display, for example `Ubuntu 24.04 LTS`.
  final String? prettyName;

  /// SSH keep-alive interval; [Duration.zero] turns it off.
  final Duration keepAlive;

  /// Snippet whose command runs when the shell opens (optional).
  final String? startupSnippetId;

  @override
  RecordType get type => RecordType.host;

  Host copyWith({
    String? id,
    String? label,
    String? address,
    int? port,
    String? username,
    AuthRef? auth,
    String? groupId,
    bool clearGroup = false,
    List<String>? tags,
    String? jumpHostId,
    String? osId,
    String? prettyName,
    Duration? keepAlive,
    String? startupSnippetId,
    bool clearStartupSnippet = false,
    bool clearJump = false,
    bool clearAuth = false,
  }) => Host(
    id: id ?? this.id,
    label: label ?? this.label,
    address: address ?? this.address,
    port: port ?? this.port,
    username: username ?? this.username,
    auth: clearAuth ? null : (auth ?? this.auth),
    groupId: clearGroup ? null : (groupId ?? this.groupId),
    tags: tags ?? this.tags,
    jumpHostId: clearJump ? null : (jumpHostId ?? this.jumpHostId),
    osId: osId ?? this.osId,
    prettyName: prettyName ?? this.prettyName,
    keepAlive: keepAlive ?? this.keepAlive,
    startupSnippetId: clearStartupSnippet
        ? null
        : (startupSnippetId ?? this.startupSnippetId),
  );

  @override
  Map<String, Object?> toData() => {
    'label': label,
    'address': address,
    'port': port,
    'username': username,
    if (auth != null) 'auth': auth!.toJson(),
    if (groupId != null) 'groupId': groupId,
    'tags': tags,
    if (jumpHostId != null) 'jumpHostId': jumpHostId,
    if (osId != null) 'osId': osId,
    if (prettyName != null) 'prettyName': prettyName,
    'keepAliveSeconds': keepAlive.inSeconds,
    if (startupSnippetId != null) 'startupSnippetId': startupSnippetId,
  };

  factory Host.fromRecord(SyncRecord r) {
    final d = r.data;
    return Host(
      id: r.id,
      label: d['label'] as String? ?? '',
      address: d['address'] as String? ?? '',
      port: (d['port'] as num?)?.toInt() ?? 22,
      username: d['username'] as String? ?? '',
      auth: AuthRef.fromJson(d['auth']),
      groupId: d['groupId'] as String?,
      tags: stringList(d['tags']),
      jumpHostId: d['jumpHostId'] as String?,
      osId: d['osId'] as String?,
      prettyName: d['prettyName'] as String?,
      keepAlive: Duration(
        seconds: (d['keepAliveSeconds'] as num?)?.toInt() ?? 30,
      ),
      startupSnippetId: d['startupSnippetId'] as String?,
    );
  }
}

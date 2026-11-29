/// The kinds of record the store holds. The wire name is the enum name.
enum RecordType {
  host,
  group,
  identity,
  sshkey,
  snippet,
  forward,
  knownhost,
  setting;

  static RecordType fromName(String name) =>
      RecordType.values.firstWhere((t) => t.name == name);
}

/// The unit of storage and of sync: one JSON-able envelope around a typed
/// payload. Conflict resolution is last-writer-wins on [updatedAt]; a delete
/// is a tombstone (`deleted: true`) so it can sync like any other change.
class SyncRecord {
  const SyncRecord({
    required this.id,
    required this.type,
    required this.updatedAt,
    required this.deviceId,
    this.deleted = false,
    this.data = const <String, Object?>{},
  });

  /// UUID v4.
  final String id;
  final RecordType type;

  /// Milliseconds since the epoch, set by the writer.
  final int updatedAt;

  /// Install that made the last change (tie-breaker for equal [updatedAt]).
  final String deviceId;
  final bool deleted;

  /// Type-specific payload; see the models in `lib/data/models`.
  final Map<String, Object?> data;

  SyncRecord copyWith({
    int? updatedAt,
    String? deviceId,
    bool? deleted,
    Map<String, Object?>? data,
  }) => SyncRecord(
    id: id,
    type: type,
    updatedAt: updatedAt ?? this.updatedAt,
    deviceId: deviceId ?? this.deviceId,
    deleted: deleted ?? this.deleted,
    data: data ?? this.data,
  );

  /// True when this record should replace [other] (same id) in a merge.
  bool winsOver(SyncRecord other) {
    if (updatedAt != other.updatedAt) {
      return updatedAt > other.updatedAt;
    }
    // Equal time: a tombstone wins (a delete is never silently undone), then
    // the higher deviceId.
    if (deleted != other.deleted) {
      return deleted;
    }
    return deviceId.compareTo(other.deviceId) > 0;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'updatedAt': updatedAt,
    'deviceId': deviceId,
    'deleted': deleted,
    'data': data,
  };

  factory SyncRecord.fromJson(Map<String, Object?> json) => SyncRecord(
    id: json['id']! as String,
    type: RecordType.fromName(json['type']! as String),
    updatedAt: (json['updatedAt']! as num).toInt(),
    deviceId: json['deviceId']! as String,
    deleted: json['deleted'] as bool? ?? false,
    data: Map<String, Object?>.from(json['data'] as Map? ?? const {}),
  );

  @override
  bool operator ==(Object other) =>
      other is SyncRecord &&
      other.id == id &&
      other.type == type &&
      other.updatedAt == updatedAt &&
      other.deviceId == deviceId &&
      other.deleted == deleted;

  @override
  int get hashCode => Object.hash(id, type, updatedAt, deviceId, deleted);

  @override
  String toString() => 'SyncRecord($type $id @$updatedAt del=$deleted)';
}

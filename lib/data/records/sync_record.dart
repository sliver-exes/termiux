/// The kinds of record the store holds. The wire name is the enum name.
enum RecordType {
  host,
  group,
  identity,
  sshkey,
  snippet,
  forward,
  knownhost,
  setting,

  /// A record whose type this build does not know (written by a newer app).
  /// It is kept opaque: [SyncRecord.rawType] holds the wire name, so it is
  /// written back and synced unchanged.
  unknown;

  /// The type for the wire [name], or null when this build does not know it.
  static RecordType? tryFromName(String name) {
    for (final t in values) {
      if (t != unknown && t.name == name) {
        return t;
      }
    }
    return null;
  }

  static RecordType fromName(String name) =>
      tryFromName(name) ?? (throw StateError('Unknown record type "$name"'));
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
    this.rawType,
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

  /// Wire name of an unknown [type] (null for known types).
  final String? rawType;

  /// The type name as written to disk and to the remote.
  String get wireType => type == RecordType.unknown ? (rawType ?? 'unknown') : type.name;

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
    rawType: rawType,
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
    'type': wireType,
    'updatedAt': updatedAt,
    'deviceId': deviceId,
    'deleted': deleted,
    'data': data,
  };

  /// Throws [TypeError] or [FormatException] on a malformed envelope. A type
  /// name this build does not know decodes as [RecordType.unknown] with the
  /// name kept in [rawType].
  factory SyncRecord.fromJson(Map<String, Object?> json) {
    final name = json['type']! as String;
    final type = RecordType.tryFromName(name);
    return SyncRecord(
      id: json['id']! as String,
      type: type ?? RecordType.unknown,
      rawType: type == null ? name : null,
      updatedAt: (json['updatedAt']! as num).toInt(),
      deviceId: json['deviceId']! as String,
      deleted: json['deleted'] as bool? ?? false,
      data: Map<String, Object?>.from(json['data'] as Map? ?? const {}),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SyncRecord &&
      other.id == id &&
      other.type == type &&
      other.rawType == rawType &&
      other.updatedAt == updatedAt &&
      other.deviceId == deviceId &&
      other.deleted == deleted;

  @override
  int get hashCode => Object.hash(id, type, rawType, updatedAt, deviceId, deleted);

  @override
  String toString() => 'SyncRecord($type $id @$updatedAt del=$deleted)';
}

/// Result of decoding a list of stored records one by one.
class DecodedRecords {
  const DecodedRecords(this.records, this.rejected);

  /// Records that decoded, including opaque unknown-type ones.
  final List<SyncRecord> records;

  /// Raw entries that could not be decoded at all (malformed envelope). They
  /// are kept so the next write does not erase a newer version's data.
  final List<Map<String, Object?>> rejected;
}

/// Decodes [raw] record by record: one bad entry never fails the rest.
DecodedRecords decodeRecordList(Iterable<Object?> raw) {
  final records = <SyncRecord>[];
  final rejected = <Map<String, Object?>>[];
  for (final entry in raw) {
    try {
      records.add(SyncRecord.fromJson(Map<String, Object?>.from(entry! as Map)));
    } on Object {
      if (entry is Map) {
        rejected.add(Map<String, Object?>.from(entry));
      }
    }
  }
  return DecodedRecords(records, rejected);
}

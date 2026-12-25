import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:termiux/core/offload.dart';
import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:uuid/uuid.dart';

/// What changed in the store; [record] is the new state (a tombstone for a
/// delete). Emitted after the change is durable on disk.
class RecordChange {
  const RecordChange(this.record, {this.fromSync = false});
  final SyncRecord record;

  /// True when the change came from [RecordStore.merge] (a sync), so the sync
  /// engine does not echo it back.
  final bool fromSync;
}

/// The store file exists but its key is gone from the [SecretStore] (for
/// example after a restore to a new phone or a Keystore reset). [RecordStore.open]
/// throws this instead of making a new key, which would overwrite the file
/// with an empty vault the next time anything is saved.
class StoreKeyMissing implements Exception {
  const StoreKeyMissing(this.file);
  final File file;

  @override
  String toString() =>
      'StoreKeyMissing: the key for ${file.path} is not available';
}

/// One record to create or replace in [RecordStore.upsertAll].
class RecordDraft {
  const RecordDraft(this.type, this.data, {this.id});
  final RecordType type;
  final Map<String, Object?> data;

  /// Null creates a new record with a fresh id.
  final String? id;
}

/// All of the user's data in one encrypted local file.
///
/// * File: `"TMX1" | VaultCrypto.seal output` (AES-256-GCM), plaintext is UTF-8 JSON `{"v":1,"records":[...]}`.
/// * Key: 32 random bytes in [SecretStore] (Android Keystore in production).
/// * Writes are atomic: temp file, flush, rename over the target.
/// * The whole set is held in memory (small by design: hosts, keys, ...).
///
/// Call [open] once before anything else.
class RecordStore {
  RecordStore({
    required this.file,
    required SecretStore secrets,
    VaultCrypto? crypto,
    int Function()? clock,
    Uuid? uuid,
    this.writeDelay = const Duration(milliseconds: 150),
  }) : _secrets = secrets,
       _crypto = crypto ?? DartVaultCrypto(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _uuid = uuid ?? const Uuid();

  static const keySecretName = 'termiux.store_key';
  static const deviceIdSecretName = 'termiux.device_id';
  static const _magic = <int>[0x54, 0x4d, 0x58, 0x31]; // "TMX1"

  final File file;

  /// Saves made within this window of each other share one file write.
  final Duration writeDelay;
  final SecretStore _secrets;
  final int Function() _clock;
  final Uuid _uuid;
  final VaultCrypto _crypto;

  final Map<String, SyncRecord> _records = <String, SyncRecord>{};
  // Sync delivery: a merge emits one change per record in a row, and the
  // listeners that coalesce a burst (repositories, the sync engine) rely on all
  // of them arriving before the next microtask. An async broadcast controller
  // hands out one event per microtask, which defeats that.
  final StreamController<RecordChange> _changes =
      StreamController<RecordChange>.broadcast(sync: true);
  // Not final: open() runs again after an unreadable file is set aside.
  late Uint8List _key;
  late String _deviceId;
  bool _opened = false;
  Future<void> _writeChain = Future<void>.value();
  // Entries of the file that did not decode (damaged, or from a newer app):
  // written back unchanged by every save.
  List<Map<String, Object?>> _rejected = const [];

  /// Stable id of this install (random UUID, created once).
  String get deviceId => _deviceId;

  Future<void> open() async {
    if (_opened) {
      return;
    }
    // The two secure-storage reads and the file read are independent: start
    // them together (each Keystore read costs tens of ms).
    final (keyRead, deviceRead, fileBytes) = await (
      _secrets.read(keySecretName),
      _secrets.read(deviceIdSecretName),
      file.exists().then<Uint8List?>((e) => e ? file.readAsBytes() : null),
    ).wait;
    var keyText = keyRead;
    if (keyText == null) {
      if (fileBytes != null) {
        throw StoreKeyMissing(file);
      }
      keyText = base64Encode(await _crypto.randomBytes(VaultCrypto.keyLength));
      await _secrets.write(keySecretName, keyText);
    }
    _key = base64Decode(keyText);

    var device = deviceRead;
    if (device == null) {
      device = _uuid.v4();
      await _secrets.write(deviceIdSecretName, device);
    }
    _deviceId = device;

    if (fileBytes != null) {
      final decoded = await _decrypt(fileBytes);
      _rejected = decoded.rejected;
      for (final record in decoded.records) {
        _records[record.id] = record;
      }
    }
    _opened = true;
  }

  /// Renames the unreadable store [file] to `<name>.lost-<millis>` (kept, so
  /// nothing is destroyed) and returns it. A fresh store can then be opened
  /// at the original path.
  static Future<File> setAside(File file, {int? now}) => file.rename(
    '${file.path}.lost-${now ?? DateTime.now().millisecondsSinceEpoch}',
  );

  /// Stream of every change made after it was subscribed to, optionally
  /// filtered to one [type].
  Stream<RecordChange> changes({RecordType? type}) => type == null
      ? _changes.stream
      : _changes.stream.where((c) => c.record.type == type);

  SyncRecord? get(String id) => _records[id];

  /// Live (not deleted) records of [type], oldest first.
  List<SyncRecord> query(RecordType type, {bool includeDeleted = false}) {
    final out = _records.values
        .where((r) => r.type == type && (includeDeleted || !r.deleted))
        .toList();
    out.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return out;
  }

  /// Every record including tombstones. This is what a sync pushes.
  List<SyncRecord> all() => List<SyncRecord>.unmodifiable(_records.values);

  /// Creates or replaces the record [id] (a new UUID when null) and stamps it
  /// with the current time and this device. Returns the stored record.
  Future<SyncRecord> upsert(
    RecordType type,
    Map<String, Object?> data, {
    String? id,
  }) async {
    _checkOpen();
    final record = SyncRecord(
      id: id ?? _uuid.v4(),
      type: type,
      updatedAt: _nextStamp(_records[id]),
      deviceId: _deviceId,
      data: data,
    );
    await _commit(record);
    return record;
  }

  /// [upsert] for many records with a single write of the store file. Emits
  /// one change per record once the write is durable; if the write fails none
  /// of them is kept. Returns the stored records in the order of [drafts].
  Future<List<SyncRecord>> upsertAll(Iterable<RecordDraft> drafts) async {
    _checkOpen();
    final records = _draftRecords(drafts);
    await _commitAll(records);
    return records;
  }

  /// [delete] for many records with a single write of the store file. Ids
  /// that are unknown or already deleted are skipped.
  Future<void> deleteAll(Iterable<String> ids) async {
    _checkOpen();
    await _commitAll(_tombstones(ids));
  }

  /// [upsertAll] and [deleteAll] in one write of the store file, so a failure
  /// can never leave only half of the change. Returns the upserted records.
  Future<List<SyncRecord>> applyAll({
    Iterable<RecordDraft> upserts = const [],
    Iterable<String> deletes = const [],
  }) async {
    _checkOpen();
    final records = _draftRecords(upserts);
    final written = {for (final r in records) r.id};
    final tombstones = _tombstones(deletes.where((id) => !written.contains(id)));
    await _commitAll([...records, ...tombstones]);
    return records;
  }

  List<SyncRecord> _draftRecords(Iterable<RecordDraft> drafts) {
    final records = <SyncRecord>[];
    for (final d in drafts) {
      final id = d.id ?? _uuid.v4();
      records.add(
        SyncRecord(
          id: id,
          type: d.type,
          updatedAt: _nextStamp(_latest(records, id)),
          deviceId: _deviceId,
          data: d.data,
        ),
      );
    }
    return records;
  }

  List<SyncRecord> _tombstones(Iterable<String> ids) {
    final tombstones = <SyncRecord>[];
    for (final id in ids.toSet()) {
      final existing = _records[id];
      if (existing == null || existing.deleted) {
        continue;
      }
      tombstones.add(
        existing.copyWith(
          updatedAt: _nextStamp(existing),
          deviceId: _deviceId,
          deleted: true,
        ),
      );
    }
    return tombstones;
  }

  /// Soft delete: replaces the record with a tombstone. The tombstone keeps
  /// the record's data (Recently Deleted can restore it) until it is purged
  /// forever or garbage-collected after 90 days.
  Future<void> delete(String id) async {
    _checkOpen();
    final existing = _records[id];
    if (existing == null || existing.deleted) {
      return;
    }
    await _commit(
      existing.copyWith(
        updatedAt: _nextStamp(existing),
        deviceId: _deviceId,
        deleted: true,
      ),
    );
  }

  /// Tombstones that still hold their data, newest deletion first.
  List<SyncRecord> trash() =>
      _records.values.where((r) => r.deleted && r.data.isNotEmpty).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// Brings a trashed record back as a new version, newer than the tombstone
  /// (so it wins everywhere). Null when there is nothing to restore.
  Future<SyncRecord?> restore(String id) async {
    _checkOpen();
    final t = _records[id];
    if (t == null || !t.deleted || t.data.isEmpty) {
      return null;
    }
    final record = t.copyWith(
      updatedAt: _nextStamp(t),
      deviceId: _deviceId,
      deleted: false,
    );
    await _commit(record);
    return record;
  }

  /// Re-writes the live record [id] as a new version stamped after [above]
  /// (a tombstone this device chose not to accept), so it wins everywhere.
  Future<SyncRecord?> reassert(String id, {required int above}) async {
    _checkOpen();
    final r = _records[id];
    if (r == null || r.deleted) {
      return null;
    }
    final stamp = _nextStamp(r);
    final record = r.copyWith(
      updatedAt: stamp > above ? stamp : above + 1,
      deviceId: _deviceId,
    );
    await _commit(record);
    return record;
  }

  /// Delete forever: clears the tombstone's data, as a new version that
  /// syncs like any change (a purged tombstone).
  Future<void> purgeForever(String id) async {
    _checkOpen();
    final t = _records[id];
    if (t == null || !t.deleted || t.data.isEmpty) {
      return;
    }
    await _commit(
      t.copyWith(
        updatedAt: _nextStamp(t),
        deviceId: _deviceId,
        data: const <String, Object?>{},
      ),
    );
  }

  /// Applies records from another device. Last writer wins per record; only
  /// winners are written. Returns the records that changed locally.
  Future<List<SyncRecord>> merge(Iterable<SyncRecord> incoming) async {
    _checkOpen();
    final applied = <SyncRecord>[];
    final previous = <String, SyncRecord?>{};
    for (final record in incoming) {
      final local = _records[record.id];
      if (local == null || record.winsOver(local)) {
        previous.putIfAbsent(record.id, () => local);
        _records[record.id] = record;
        applied.add(record);
      }
    }
    if (applied.isNotEmpty) {
      try {
        await _persist();
      } catch (_) {
        for (final record in applied) {
          _rollback(record.id, record, previous[record.id]);
        }
        rethrow;
      }
      for (final record in applied) {
        _emit(RecordChange(record, fromSync: true));
      }
    }
    return applied;
  }

  /// Permanently removes tombstones [ids] (garbage collection after the
  /// remote copy is gone). Live records are never touched. Emits no change.
  Future<int> purgeTombstones(Iterable<String> ids) async {
    _checkOpen();
    final gone = <SyncRecord>[];
    for (final id in ids) {
      final record = _records[id];
      if (record != null && record.deleted) {
        _records.remove(id);
        gone.add(record);
      }
    }
    if (gone.isNotEmpty) {
      try {
        await _persist();
      } catch (_) {
        for (final record in gone) {
          _records.putIfAbsent(record.id, () => record);
        }
        rethrow;
      }
    }
    return gone.length;
  }

  /// Completes when every write started so far has finished (tests use this
  /// before deleting the store directory).
  Future<void> flush() async {
    _startWrite();
    await _writeChain;
  }

  Future<void> close() => _changes.close();

  /// Emits unless [close] ran while the write was in flight; the record is
  /// already on disk then, so a late event must not throw.
  void _emit(RecordChange change) {
    if (!_changes.isClosed) {
      _changes.add(change);
    }
  }

  // The newest version of [id]: one made earlier in the same batch, else the
  // stored one.
  SyncRecord? _latest(List<SyncRecord> batch, String id) {
    for (final r in batch.reversed) {
      if (r.id == id) {
        return r;
      }
    }
    return _records[id];
  }

  // Strictly increasing per record, even with a coarse or skewed clock.
  int _nextStamp(SyncRecord? previous) {
    final now = _clock();
    return previous != null && now <= previous.updatedAt
        ? previous.updatedAt + 1
        : now;
  }

  Future<void> _commit(SyncRecord record) async {
    final previous = _records[record.id];
    _records[record.id] = record;
    try {
      await _persist();
    } catch (_) {
      _rollback(record.id, record, previous);
      rethrow;
    }
    _emit(RecordChange(record));
  }

  // [_commit] for a batch: memory changes first, one write, then the events.
  Future<void> _commitAll(List<SyncRecord> records) async {
    if (records.isEmpty) {
      return;
    }
    final previous = <String, SyncRecord?>{};
    for (final record in records) {
      previous.putIfAbsent(record.id, () => _records[record.id]);
      _records[record.id] = record;
    }
    try {
      await _persist();
    } catch (_) {
      for (final record in records.reversed) {
        _rollback(record.id, record, previous[record.id]);
      }
      rethrow;
    }
    for (final record in records) {
      _emit(RecordChange(record));
    }
  }

  // Puts [previous] back when the write of [failed] did not reach the disk,
  // unless a later write has already replaced it.
  void _rollback(String id, SyncRecord failed, SyncRecord? previous) {
    if (!identical(_records[id], failed)) {
      return;
    }
    if (previous == null) {
      _records.remove(id);
    } else {
      _records[id] = previous;
    }
  }

  void _checkOpen() {
    if (!_opened) {
      throw StateError('RecordStore.open() was not called');
    }
  }

  // Saves within [writeDelay] of each other share one file write, which
  // snapshots the newest state. Every caller gets that write's outcome. Writes
  // are serialised so they never interleave.
  Completer<void>? _batch;
  Timer? _batchTimer;

  Future<void> _persist() {
    var batch = _batch;
    if (batch == null) {
      batch = _batch = Completer<void>();
      if (writeDelay == Duration.zero) {
        // No window: write on the next microtask, which still lets saves of
        // the same turn share the write, and leaves no timer behind.
        scheduleMicrotask(_startWrite);
      } else {
        _batchTimer = Timer(writeDelay, _startWrite);
      }
    }
    return batch.future;
  }

  void _startWrite() {
    final batch = _batch;
    if (batch == null) {
      return;
    }
    _batch = null;
    _batchTimer?.cancel();
    _batchTimer = null;
    final next = _writeChain.then((_) => _writeFile());
    _writeChain = next.catchError((Object _) {});
    next.then(
      (_) => batch.complete(),
      onError: batch.completeError,
    );
  }

  Future<void> _writeFile() async {
    final records = _records.values.toList(growable: false);
    // JSON encoding of a big vault runs off the UI isolate.
    final rejected = _rejected;
    final plain = await offload(
      _encodeRecords,
      (records, rejected),
      size: _estimateSize(records) + _estimateRawSize(rejected),
      threshold: _encodeOffloadThreshold,
    );
    final sealed = await _crypto.seal(_key, plain);
    final bytes = Uint8List(_magic.length + sealed.length)
      ..setRange(0, _magic.length, _magic)
      ..setRange(_magic.length, _magic.length + sealed.length, sealed);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    final raf = await tmp.open(mode: FileMode.write);
    try {
      await raf.writeFrom(bytes);
      await raf.flush();
    } finally {
      await raf.close();
    }
    await tmp.rename(file.path);
  }

  Future<DecodedRecords> _decrypt(Uint8List bytes) async {
    if (bytes.length < _magic.length + 12 + 16 ||
        !_magic.indexed.every((e) => bytes[e.$1] == e.$2)) {
      throw const FormatException('Not a Termiux store file');
    }
    final plain = await _crypto.open(_key, bytes.sublist(_magic.length));
    // Decoding a big vault runs off the UI isolate.
    return offload(_decodeRecords, plain, size: plain.length);
  }
}

/// Encoding above this size runs off the UI isolate.
const _encodeOffloadThreshold = 256 * 1024;

/// Approximate JSON size of [records]: a fixed cost per record plus the actual
/// length of every string in its data (notes and key material dominate),
/// found by walking nested maps and lists.
int _estimateSize(List<SyncRecord> records) {
  var n = 0;
  for (final r in records) {
    n += 200 + _valueSize(r.data);
  }
  return n;
}

int _estimateRawSize(List<Map<String, Object?>> raw) {
  var n = 0;
  for (final r in raw) {
    n += 200 + _valueSize(r);
  }
  return n;
}

int _valueSize(Object? v) {
  if (v is String) {
    return v.length + 2;
  }
  if (v is Map) {
    var n = 2;
    for (final e in v.entries) {
      n += _valueSize(e.key) + 1 + _valueSize(e.value);
    }
    return n;
  }
  if (v is List) {
    var n = 2;
    for (final e in v) {
      n += _valueSize(e) + 1;
    }
    return n;
  }
  return 8;
}

Uint8List _encodeRecords((List<SyncRecord>, List<Map<String, Object?>>) a) =>
    Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'v': 1,
          'records': [for (final r in a.$1) r.toJson(), ...a.$2],
        }),
      ),
    );

DecodedRecords _decodeRecords(Uint8List plain) {
  final json = jsonDecode(utf8.decode(plain)) as Map<String, Object?>;
  return decodeRecordList(json['records']! as List);
}

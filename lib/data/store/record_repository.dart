import 'dart:async';

import 'package:termiux/data/models/record_model.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';

/// Typed access to one record type. Create one per model through
/// `Repositories` (see `lib/app/services.dart`).
class RecordRepository<T extends RecordModel> {
  RecordRepository(this._store, this._type, this._fromRecord);

  final RecordStore _store;
  final RecordType _type;
  final T Function(SyncRecord) _fromRecord;

  List<T> list() => [for (final r in _store.query(_type)) _fromRecord(r)];

  T? get(String id) {
    final r = _store.get(id);
    return r == null || r.deleted || r.type != _type ? null : _fromRecord(r);
  }

  /// Saves [model]; an empty id creates a new record. Returns the saved one.
  Future<T> save(T model) async {
    final r = await _store.upsert(
      _type,
      model.toData(),
      id: model.id.isEmpty ? null : model.id,
    );
    return _fromRecord(r);
  }

  /// [save] for many models with one write of the store.
  Future<List<T>> saveAll(Iterable<T> models) async {
    final rs = await _store.upsertAll([
      for (final m in models)
        RecordDraft(_type, m.toData(), id: m.id.isEmpty ? null : m.id),
    ]);
    return [for (final r in rs) _fromRecord(r)];
  }

  Future<void> delete(String id) => _store.delete(id);

  Future<void> deleteAll(Iterable<String> ids) => _store.deleteAll(ids);

  // Shared by every subscriber of [watch]: the typed list is built once per
  // burst of changes, not once per listener.
  final Set<MultiStreamController<List<T>>> _listeners = {};
  StreamSubscription<RecordChange>? _sub;
  List<T>? _latest;
  bool _queued = false;

  /// Emits the current list now and again after every change of this type.
  /// Each listener gets its own copy of the shared list.
  Stream<List<T>> watch() => Stream<List<T>>.multi((c) {
    if (_listeners.isEmpty) {
      _latest = list();
      // A merge emits one change per record; list once per burst.
      _sub = _store.changes(type: _type).listen((_) {
        if (_queued) {
          return;
        }
        _queued = true;
        scheduleMicrotask(_publish);
      });
    }
    _listeners.add(c);
    c.add(List<T>.of(_latest!));
    c.onCancel = () {
      _listeners.remove(c);
      if (_listeners.isEmpty) {
        _sub?.cancel();
        _sub = null;
        _latest = null;
        _queued = false;
      }
    };
  });

  void _publish() {
    _queued = false;
    if (_listeners.isEmpty) {
      return;
    }
    final next = list();
    _latest = next;
    for (final c in List.of(_listeners)) {
      c.add(List<T>.of(next));
    }
  }
}

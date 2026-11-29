import 'package:termiux/data/records/sync_record.dart';

/// A typed view over one [SyncRecord]. Models are immutable; saving one goes
/// through `RecordRepository.save`, which assigns the id for a new model.
abstract class RecordModel {
  const RecordModel({required this.id});

  /// Empty for a model that has not been saved yet.
  final String id;

  RecordType get type;

  /// The `data` map of the record. Only JSON types.
  Map<String, Object?> toData();
}

List<String> stringList(Object? value) => [
  for (final e in (value as List? ?? const <Object?>[])) e as String,
];

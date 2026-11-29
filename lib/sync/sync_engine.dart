import 'package:termiux/data/records/sync_record.dart';

enum SyncPhase { disabled, idle, syncing, error }

class SyncState {
  const SyncState(this.phase, {this.lastSyncAt, this.error});
  final SyncPhase phase;
  final DateTime? lastSyncAt;
  final String? error;
}

class SyncResult {
  const SyncResult({
    this.pushed = 0,
    this.pulled = 0,
    this.conflictsResolved = 0,
  });
  final int pushed;
  final int pulled;

  /// Records where both sides changed and last-writer-wins picked one.
  final int conflictsResolved;
}

/// Syncs the [RecordStore] with a remote. Interface only in P0; the rclone
/// based implementation is P1. Contract for implementers:
///
/// * Push `RecordStore.all()` (tombstones included), pull remote records,
///   apply them with `RecordStore.merge` (last writer wins per record).
/// * The remote copy must be encrypted client-side. Never upload the local
///   store file or its key, and never log record data.
/// * [syncNow] is idempotent and safe to call concurrently (second call joins
///   the first).
abstract interface class SyncEngine {
  SyncState get state;
  Stream<SyncState> get stateChanges;

  /// Whether a remote is configured.
  bool get isConfigured;

  Future<SyncResult> syncNow();
}

/// Optional hook so a UI can show what a sync merged.
typedef SyncRecordListener = void Function(SyncRecord record);

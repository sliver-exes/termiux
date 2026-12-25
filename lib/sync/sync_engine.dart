
enum SyncPhase { disabled, idle, syncing, error }

class SyncState {
  const SyncState(
    this.phase, {
    this.lastSyncAt,
    this.error,
    this.pending = 0,
    this.needsPassphrase = false,
    this.heldDeletes = 0,
    this.heldBy = const <String>[],
  });
  final SyncPhase phase;
  final DateTime? lastSyncAt;
  final String? error;

  /// Local records not yet on the remote.
  final int pending;

  /// The vault passphrase was changed on another device; join again.
  final bool needsPassphrase;

  /// Incoming deletions paused by the mass-delete guard (not applied yet).
  final int heldDeletes;

  /// Device ids that made the held deletions.
  final List<String> heldBy;
}

class SyncResult {
  const SyncResult({
    this.pushed = 0,
    this.pulled = 0,
    this.conflictsResolved = 0,
    this.unreadable = 0,
    this.unknown = 0,
    this.purged = 0,
  });
  final int pushed;
  final int pulled;

  /// Records where both sides changed and last-writer-wins picked one.
  final int conflictsResolved;

  /// Remote files that could not be fetched or opened (retried next sync).
  final int unreadable;

  /// Remote files no known record type opens (e.g. written by a newer
  /// build). Left untouched on the remote and never shown; not an error.
  final int unknown;

  /// Old tombstones garbage-collected.
  final int purged;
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

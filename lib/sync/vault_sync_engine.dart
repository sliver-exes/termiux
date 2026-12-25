import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/backup_codec.dart';
import 'package:termiux/sync/rclone_remote.dart';
import 'package:termiux/sync/record_sealer.dart';
import 'package:termiux/sync/sync_engine.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/sync_state_store.dart';

/// Incoming deletions of live local records, paused for confirmation when
/// there are more than [massDeleteCount] of them in one sync, or (from
/// [massDeleteMinForRatio]) more than [massDeleteRatio] of the live records.
const massDeleteCount = 5;
const massDeleteRatio = 0.2;
const massDeleteMinForRatio = 3;

/// The guard rule, shared by incoming sync tombstones and replace imports.
bool isMassDelete(int deleting, int live) =>
    deleting > massDeleteCount ||
    (deleting >= massDeleteMinForRatio && deleting > live * massDeleteRatio);

/// A record file bigger than this is not a record (they are a few KiB): it is
/// never downloaded and counts as unreadable.
const maxRecordBytes = 1024 * 1024;

/// `vault.json` is read with this cap; a longer file is refused.
const maxHeaderBytes = 64 * 1024;

class HeldDeletes {
  const HeldDeletes({required this.records, required this.sigs});
  final List<SyncRecord> records;
  final Map<String, String> sigs;
  int get count => records.length;
  List<String> get devices => {for (final r in records) r.deviceId}.toList();
}

/// Multi-device sync through any rclone remote.
///
/// Remote layout under `<remote>:<folder>/termiux/`:
/// * `vault.json` ([VaultHeader]): KDF, salt, key-check blob. No secrets.
/// * `<recordsDir>/<id>.bin`: one record each, sealed with the vault key,
///   AAD `"<id>|<type>"`.
/// * `backups/termiux-backup-<date>.tvault`: optional encrypted backups.
///
/// The vault key is `VaultCrypto.deriveKey(passphrase, salt)`; it is kept in
/// the secret store so the passphrase is only typed on setup.
///
/// A sync never deletes a remote record, except tombstones older than
/// [tombstoneRetention] (and the superseded generation directory,
/// [retiredRetention] after a passphrase change).
class VaultSyncEngine implements SyncEngine {
  VaultSyncEngine({
    required this.store,
    required RcloneRunner rclone,
    required this.stateStore,
    required this.stagingDir,
    VaultCrypto? crypto,
    int Function()? clock,
  }) : remote = RcloneRemote(rclone),
       _crypto = crypto ?? DartVaultCrypto(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    _sealer = RecordSealer(_crypto);
  }

  static const _checkPlain = 'termiux-vault-ok';
  static const _checkAad = 'termiux-vault-check';

  final RecordStore store;
  final RcloneRemote remote;
  final SyncStateStore stateStore;

  /// Scratch space for downloads and uploads; wiped around every run.
  final Directory stagingDir;
  final VaultCrypto _crypto;
  final int Function() _clock;
  late final RecordSealer _sealer;

  SyncLocalState _local = SyncLocalState();
  Uint8List? _key;
  bool _syncing = false;
  bool _emitQueued = false;
  bool _editedDuringSync = false;

  /// Seals [records] into [dir] for rclone to copy. The files are throwaway,
  /// so no fsync; written in small parallel batches.
  Future<void> _stageRecords(
    Directory dir,
    Uint8List key,
    List<SyncRecord> records,
  ) async {
    const batch = 8;
    for (var i = 0; i < records.length; i += batch) {
      if (i > 0 && i % yieldEvery == 0) {
        await _yieldToUi();
      }
      final end = i + batch < records.length ? i + batch : records.length;
      await Future.wait([
        for (final r in records.sublist(i, end))
          () async {
            await File(
              p.join(dir.path, '${r.id}.bin'),
            ).writeAsBytes(await _sealer.seal(key, r));
          }(),
      ]);
    }
  }

  /// Records sealed, opened or staged between two yields to the event loop.
  static const yieldEvery = 16;

  /// Lets a frame run: awaiting a completed future only drains microtasks,
  /// so a long record loop would otherwise block the UI isolate.
  static Future<void> _yieldToUi() => Future<void>.delayed(Duration.zero);

  Future<SyncResult>? _inFlight;
  Future<void> _lock = Future<void>.value();
  StreamSubscription<RecordChange>? _sub;
  final StreamController<SyncState> _states =
      StreamController<SyncState>.broadcast();

  /// Loads the saved state; call once at startup.
  Future<void> init() async {
    _local = await stateStore.load();
    _key = await stateStore.readKey();
    if (_key == null && _local.vaultId != null) {
      _local = SyncLocalState()..config = _local.config;
    }
    _sub ??= store.changes().listen((c) {
      if (!c.fromSync && _inFlight != null) {
        _editedDuringSync = true;
      }
      _emitSoon();
    });
    _emit();
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    await _states.close();
  }

  // ---- SyncEngine ---------------------------------------------------------

  SyncConfig? get config => _local.config;

  /// A remote is chosen (a vault may not exist yet).
  bool get hasRemote => _local.config != null;

  /// This device holds the vault key and a remote: syncs can run.
  @override
  bool get isConfigured => _local.config != null && _key != null;

  @override
  SyncState get state => _currentState();

  @override
  Stream<SyncState> get stateChanges => _states.stream;

  int get pendingCount => _pending(store.all()).length;

  SyncState _currentState() => SyncState(
    !isConfigured
        // A reset after a damaged state file carries an error to show.
        ? (_local.lastError != null ? SyncPhase.error : SyncPhase.disabled)
        : _syncing
        ? SyncPhase.syncing
        : _local.lastError != null
        ? SyncPhase.error
        : SyncPhase.idle,
    lastSyncAt: _local.lastSyncAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(_local.lastSyncAt!),
    error: _local.lastError,
    pending: isConfigured ? pendingCount : 0,
    needsPassphrase: _local.needsPassphrase,
    heldDeletes: _held?.records.length ?? 0,
    heldBy: _held?.devices ?? const <String>[],
  );

  void _emit() {
    if (!_states.isClosed) {
      _states.add(_currentState());
    }
  }

  // A merge emits one change per record; computing the state walks every
  // record, so do it once per burst and only when someone listens.
  void _emitSoon() {
    if (_emitQueued) {
      return;
    }
    _emitQueued = true;
    scheduleMicrotask(() {
      _emitQueued = false;
      if (_states.hasListener) {
        _emit();
      }
    });
  }

  List<SyncRecord> _pending(Iterable<SyncRecord> records) => [
    for (final r in records)
      if (_local.pushed[r.id] != recordStamp(r)) r,
  ];

  // ---- setup flows --------------------------------------------------------

  /// Chooses the remote and folder. Changing it drops this device's vault
  /// membership (it has to join the vault at the new place).
  Future<void> setConfig(SyncConfig config) => _locked(() async {
    final old = _local.config;
    final changed =
        old == null ||
        old.remote != config.remote ||
        old.folder != config.folder;
    if (changed) {
      final fresh = SyncLocalState()..config = config;
      _local = fresh;
      _key = null;
      _held = null;
      await stateStore.clear();
      await stateStore.save(_local);
      _emit();
    }
  });

  /// First device: creates `vault.json` from a new passphrase, then uploads
  /// everything. Refuses when a vault is already there.
  Future<void> createVault(String passphrase) => _locked(() async {
    final cfg = _requireConfig();
    if (await _readHeader(cfg) != null) {
      throw const VaultExistsException();
    }
    final salt = await _crypto.randomBytes(16);
    final key = await _crypto.deriveKey(passphrase, salt);
    final now = _clock();
    final vaultId = _hex(await _crypto.randomBytes(16));
    final header = VaultHeader(
      kdf: _crypto.kdf,
      salt: salt,
      check: await _sealCheck(key),
      vaultId: vaultId,
      recordsDir: 'records',
      generation: 1,
      createdAt: now,
      updatedAt: now,
    );
    // Key derivation took a while: make sure nobody else created the vault
    // in the meantime before writing vault.json.
    if (await _readHeader(cfg) != null) {
      throw const VaultExistsException();
    }
    await _writeHeader(cfg, header);
    await _adopt(cfg, header, key);
    await _syncAfterSetup();
  });

  /// Another device: verifies [passphrase] against the key-check blob before
  /// anything is merged, then syncs. Also the way to re-join after the
  /// passphrase was changed elsewhere.
  Future<void> joinVault(String passphrase) => _locked(() async {
    final cfg = _requireConfig();
    final header = await _readHeader(cfg) ?? (throw const NoVaultException());
    final key = await _deriveAndVerify(passphrase, header);
    await _adopt(cfg, header, key);
    await _syncAfterSetup();
  });

  /// Re-seals every record under a new passphrase.
  ///
  /// 1. sync so this device has everything;
  /// 2. seal all records under the new key into a NEW directory
  ///    (`records-g<n>`) and upload it: the old vault is untouched meanwhile;
  /// 3. write `vault.json` last (the atomic switch);
  /// 4. the old directory stays for [retiredRetention] (listed in
  ///    `vault.json`), then a sync deletes it.
  /// An automatic backup runs first ([beforePassphraseChange]). Interrupted
  /// before 3, the old vault stays fully valid; the orphan directory is
  /// replaced on the next attempt.
  Future<void> changePassphrase(String current, String next) => _locked(
    () async {
      final cfg = _requireConfig();
      if (_key == null) {
        throw const NoVaultException();
      }
      final header = await _readHeader(cfg) ?? (throw const NoVaultException());
      await _deriveAndVerify(current, header);
      await beforePassphraseChange?.call();
      final result = await _runSync();
      if (result.unreadable > 0) {
        throw const SyncException(
          'Some remote records could not be read, so the passphrase was '
          'not changed. Sync again first.',
        );
      }
      if (result.unknown > 0) {
        // They cannot be opened here, so they cannot be re-sealed either:
        // dropping them from the new generation would lose them.
        throw const SyncException(
          'The vault holds records from a newer version of Termiux, so the '
          'passphrase was not changed. Update the app first.',
        );
      }
      final salt = await _crypto.randomBytes(16);
      final newKey = await _crypto.deriveKey(next, salt);
      final generation = header.generation + 1;
      final newDir = 'records-g$generation';
      final snapshot = store.all();
      final up = await _freshDir('rekey');
      await _stageRecords(up, newKey, snapshot);
      final newPath = '${cfg.base}/$newDir';
      await remote.purge(newPath); // leftovers of an interrupted attempt
      if (snapshot.isNotEmpty) {
        await remote.copy(up.path, newPath, ignoreTimes: true);
      }
      // Compare-and-swap: the sync above and the upload may have taken a
      // while. Switch only if vault.json is still what this device last saw
      // (its own retired-list cleanup included), and build the new header
      // from that fresh copy, not from the one read before the sync.
      final seen = _local.headerJson == null
          ? header
          : VaultHeader.decode(_local.headerJson!);
      final fresh = await _readHeader(cfg) ?? (throw const NoVaultException());
      if (!_sameHeader(fresh, seen)) {
        throw const SyncException(
          'The vault was changed from another device while the passphrase '
          'was being changed, so nothing was switched. Sync, then try '
          'again.',
        );
      }
      final newHeader = fresh.copyWith(
        kdf: _crypto.kdf,
        salt: salt,
        check: await _sealCheck(newKey),
        recordsDir: newDir,
        generation: generation,
        updatedAt: _clock(),
        retired: [
          ...fresh.retired,
          RetiredDir(
            fresh.recordsDir,
            _clock() + retiredRetention.inMilliseconds,
          ),
        ],
      );
      await _writeHeader(cfg, newHeader); // the switch
      _key = newKey;
      await stateStore.writeKey(newKey);
      _local
        ..saltB64 = base64Encode(salt)
        ..generation = generation
        ..needsPassphrase = false
        ..headerJson = newHeader.encode()
        ..resetCursor();
      for (final r in snapshot) {
        _local.pushed[r.id] = recordStamp(r);
      }
      await _refreshSigs(cfg, newHeader, snapshot.map((r) => r.id));
      await stateStore.save(_local);
      _emit();
    },
  );

  /// Removes this device's sync state and key. Local records, the rclone
  /// config and everything on the remote stay as they are.
  Future<void> forget() => _locked(() async {
    _key = null;
    _held = null;
    _local = SyncLocalState();
    await stateStore.clear();
    _emit();
  });

  // ---- sync ---------------------------------------------------------------

  /// Idempotent; a call during a running sync joins it. Throws on failure
  /// after recording the error in [state].
  ///
  /// Incremental syncs trust the remote file signature (modtime + size). With
  /// [full] every remote file is fetched again; the "Sync now" button uses it,
  /// to catch the rare change a coarse-clock backend hides behind an equal
  /// signature.
  @override
  Future<SyncResult> syncNow({bool full = false}) {
    final running = _inFlight;
    if (running != null) {
      if (!full) {
        return running;
      }
      // A full re-fetch asked for during a run must not be dropped: run it
      // after the current one, whatever its outcome.
      final chained = running.then<void>((_) {}, onError: (Object _) {}).then(
        (_) => syncNow(full: true),
      );
      return chained;
    }
    final run = _locked(() {
      if (full) {
        _local.remoteSigs = {};
      }
      return _runSync();
    });
    _inFlight = run;
    return run.whenComplete(() {
      _inFlight = null;
      // An edit made after the run took its snapshot is not in it.
      if (_editedDuringSync) {
        _editedDuringSync = false;
        unawaited(syncNow().then<void>((_) {}, onError: (Object _) {}));
      }
    });
  }

  Future<SyncResult> _runSync() async {
    if (!isConfigured) {
      return const SyncResult();
    }
    _syncing = true;
    _emit();
    try {
      final result = await _syncBody();
      _local
        ..lastSyncAt = _clock()
        ..lastError = result.unreadable > 0
            ? '${result.unreadable} remote record(s) could not be read; '
                  'will retry'
            : null;
      await stateStore.save(_local);
      return result;
    } on Object catch (e) {
      _local.lastError = e is SyncException ? e.message : 'Sync failed: $e';
      try {
        await stateStore.save(_local);
      } on Object {
        // Keep the original error; a failed save must not replace it.
      }
      rethrow;
    } finally {
      _syncing = false;
      await _wipeStaging();
      _emit();
    }
  }

  Future<SyncResult> _syncBody() async {
    final cfg = _requireConfig();
    final key = _key!;
    final header = await _readHeader(cfg) ?? (throw const NoVaultException());
    if (header.vaultId != _local.vaultId ||
        base64Encode(header.salt) != _local.saltB64) {
      _local.needsPassphrase = true;
      await stateStore.save(_local);
      throw header.vaultId != _local.vaultId
          ? const SyncException(
              'The remote folder holds a different vault. Join it again.',
            )
          : const PassphraseChangedException();
    }
    _local.headerJson = header.encode();
    final dir = '${cfg.base}/${header.recordsDir}';
    final listing = await remote.lsjson(dir) ?? const <RemoteEntry>[];
    final sigs = <String, String>{
      for (final e in listing)
        if (_idOf(e.name) != null) _idOf(e.name)!: e.signature,
    };

    // 1. Fetch new or changed files in one batch.
    final fetch = [
      for (final e in sigs.entries)
        if (_local.remoteSigs[e.key] != e.value) e.key,
    ];
    var unreadable = 0;
    var unknown = 0;
    final opened = <SyncRecord>[];
    // Oversized files stay on the remote untouched; they are not fetched.
    final tooBig = {
      for (final e in listing)
        if (e.size > maxRecordBytes && _idOf(e.name) != null) _idOf(e.name)!,
    };
    if (tooBig.isNotEmpty) {
      fetch.removeWhere(tooBig.contains);
      unreadable += tooBig.length;
    }
    if (fetch.isNotEmpty) {
      final down = await _freshDir('down');
      final list = File(p.join(stagingDir.path, 'down.txt'));
      await list.writeAsString(fetch.map((id) => '$id.bin').join('\n'));
      await remote.copy(
        dir,
        down.path,
        filesFrom: list.path,
        maxSize: '${maxRecordBytes ~/ (1024 * 1024)}M',
      );
      var n = 0;
      for (final id in fetch) {
        if (n > 0 && n % yieldEvery == 0) {
          await _yieldToUi();
        }
        n++;
        final file = File(p.join(down.path, '$id.bin'));
        if (!await file.exists()) {
          unreadable++;
          continue;
        }
        final bytes = await file.readAsBytes();
        if (bytes.length < VaultCrypto.nonceLength + VaultCrypto.tagLength) {
          unreadable++; // cut short: not a sealed record at all
          continue;
        }
        final record = await _sealer.open(
          key,
          id,
          bytes,
          hint: store.get(id)?.type,
        );
        if (record == null) {
          // No known type opens it: most likely a record type from a newer
          // build. It stays on the remote untouched and is not remembered,
          // so an update that knows the type reads it on the next sync.
          unknown++;
        } else {
          opened.add(record);
        }
      }
    }

    // 2. Merge (last writer wins; tombstone wins a tie).
    var conflicts = 0;
    for (final r in opened) {
      final mine = store.get(r.id);
      if (mine != null &&
          _local.pushed[r.id] != recordStamp(mine) &&
          recordStamp(mine) != recordStamp(r)) {
        conflicts++;
      }
    }
    // Mass-delete guard: hold back a large batch of incoming deletions.
    final incoming = <SyncRecord>[
      for (final r in opened)
        if (r.deleted && _wouldDelete(r)) r,
    ];
    final live = store.all().where((r) => !r.deleted).length;
    if (isMassDelete(incoming.length, live)) {
      final ids = incoming.map((r) => r.id).toSet();
      opened.removeWhere((r) => ids.contains(r.id));
      _held = HeldDeletes(
        records: incoming,
        sigs: {for (final r in incoming) r.id: sigs[r.id]!},
      );
    } else {
      _held = null;
    }
    final applied = await store.merge(opened);
    for (final r in opened) {
      _local.remoteSigs[r.id] = sigs[r.id]!;
      _local.pushed[r.id] = recordStamp(r);
    }
    // Files that vanished remotely: forget them so a live local copy is
    // pushed again; never delete anything here.
    for (final id in _local.remoteSigs.keys.toList()) {
      if (!sigs.containsKey(id)) {
        _local.remoteSigs.remove(id);
        _local.pushed.remove(id);
      }
    }
    await stateStore.save(_local);

    // 3. Garbage-collect old tombstones and expired old generations.
    final purged = await _collectTombstones(dir, sigs);
    await _collectRetired(cfg, header);

    // 4. Push local changes in one batch.
    _editedDuringSync = false;
    final snapshot = store.all();
    final pending = _pending(snapshot);
    if (pending.isNotEmpty) {
      final up = await _freshDir('up');
      await _stageRecords(up, key, pending);
      await remote.copy(up.path, dir, ignoreTimes: true);
      for (final r in pending) {
        _local.pushed[r.id] = recordStamp(r);
      }
      await _refreshSigs(cfg, header, pending.map((r) => r.id));
      await stateStore.save(_local);
    }

    return SyncResult(
      pushed: pending.length,
      pulled: applied.length,
      conflictsResolved: conflicts,
      unreadable: unreadable,
      unknown: unknown,
      purged: purged,
    );
  }

  bool _wouldDelete(SyncRecord incoming) {
    final mine = store.get(incoming.id);
    return mine != null && !mine.deleted && incoming.winsOver(mine);
  }

  /// Deletes old `records-g<n>` directories whose time is up and rewrites
  /// `vault.json` without them. Best effort.
  Future<void> _collectRetired(SyncConfig cfg, VaultHeader header) async {
    final now = _clock();
    final due = [
      for (final r in header.retired)
        if (r.deleteAfter <= now) r,
    ];
    if (due.isEmpty) {
      return;
    }
    try {
      for (final r in due) {
        await remote.purge('${cfg.base}/${r.dir}');
      }
      final next = header.copyWith(
        retired: [
          for (final r in header.retired)
            if (!due.contains(r)) r,
        ],
        updatedAt: now,
      );
      await _writeHeader(cfg, next);
      _local.headerJson = next.encode();
    } on SyncException {
      // Retried next sync.
    }
  }

  Future<int> _collectTombstones(String dir, Map<String, String> sigs) async {
    final cutoff = _clock() - tombstoneRetention.inMilliseconds;
    final done = <String>[];
    for (final r in store.all()) {
      if (!r.deleted || r.updatedAt >= cutoff) {
        continue;
      }
      if (!sigs.containsKey(r.id)) {
        done.add(r.id); // already gone from the remote
      } else if (_local.pushed[r.id] == recordStamp(r) &&
          _local.remoteSigs[r.id] == sigs[r.id]) {
        // The remote file is exactly the tombstone we know.
        await remote.deleteFile('$dir/${r.id}.bin');
        done.add(r.id);
      }
    }
    if (done.isEmpty) {
      return 0;
    }
    final n = await store.purgeTombstones(done);
    for (final id in done) {
      _local.remoteSigs.remove(id);
      _local.pushed.remove(id);
    }
    await stateStore.save(_local);
    return n;
  }

  /// Records the remote signatures of files we just wrote, so the next sync
  /// does not download our own upload. Best effort.
  Future<void> _refreshSigs(
    SyncConfig cfg,
    VaultHeader header,
    Iterable<String> ids,
  ) async {
    try {
      final listing = await remote.lsjson('${cfg.base}/${header.recordsDir}');
      final want = ids.toSet();
      for (final e in listing ?? const <RemoteEntry>[]) {
        final id = _idOf(e.name);
        if (id != null && want.contains(id)) {
          _local.remoteSigs[id] = e.signature;
        }
      }
    } on SyncException {
      // The next sync simply fetches them again.
    }
  }

  // ---- backup support -----------------------------------------------------

  /// The vault key with the public header data a backup needs, or null when
  /// this device has no vault (local-only mode).
  BackupKeyInfo? get vaultBackupKey {
    final key = _key;
    final text = _local.headerJson;
    if (key == null || text == null) {
      return null;
    }
    final h = VaultHeader.decode(text);
    return BackupKeyInfo(
      key: key,
      kdf: h.kdf,
      salt: h.salt,
      check: h.check,
      keyId: h.vaultId,
      kind: 'vault',
    );
  }

  /// Run just before a passphrase change (the automatic backup). If it
  /// throws, the change is aborted.
  Future<void> Function()? beforePassphraseChange;

  // ---- mass-delete guard --------------------------------------------------

  /// Incoming deletions paused for confirmation, or null.
  HeldDeletes? get held => _held;
  HeldDeletes? _held;

  /// Accepts the held deletions.
  Future<int> applyHeld() => _locked(() async {
    final h = _held;
    if (h == null) {
      return 0;
    }
    final applied = await store.merge(h.records);
    for (final r in h.records) {
      _local.remoteSigs[r.id] = h.sigs[r.id]!;
      _local.pushed[r.id] = recordStamp(r);
    }
    _held = null;
    await stateStore.save(_local);
    _emit();
    return applied.length;
  });

  /// Rejects them: each record is written again as a new version newer than
  /// the tombstone, then synced.
  Future<int> keepMine() async {
    final h = _held;
    if (h == null) {
      return 0;
    }
    var n = 0;
    await _locked(() async {
      for (final r in h.records) {
        if (await store.reassert(r.id, above: r.updatedAt) != null) {
          n++;
        }
      }
      _held = null;
      _emit();
    });
    try {
      await syncNow();
    } on Object {
      // Recorded in [state].
    }
    return n;
  }

  // ---- internals ----------------------------------------------------------

  SyncConfig _requireConfig() =>
      _local.config ?? (throw const SyncException('Choose a remote first.'));

  Future<VaultHeader?> _readHeader(SyncConfig cfg) async {
    // One byte over the cap tells a full-size file from an oversized one.
    final text = await remote.cat(
      '${cfg.base}/vault.json',
      head: maxHeaderBytes + 1,
    );
    if (text == null) {
      return null;
    }
    if (utf8.encode(text).length > maxHeaderBytes) {
      throw const SyncException('vault.json on the remote is too large.');
    }
    return VaultHeader.decode(text);
  }

  /// The fields another device changes when it rewrites `vault.json`.
  static bool _sameHeader(VaultHeader a, VaultHeader b) =>
      a.vaultId == b.vaultId &&
      a.generation == b.generation &&
      a.recordsDir == b.recordsDir &&
      a.updatedAt == b.updatedAt &&
      base64Encode(a.salt) == base64Encode(b.salt);

  Future<void> _writeHeader(SyncConfig cfg, VaultHeader header) async {
    final file = File(p.join(stagingDir.path, 'vault.json'));
    await stagingDir.create(recursive: true);
    await file.writeAsString(header.encode(), flush: true);
    try {
      await remote.copyTo(file.path, '${cfg.base}/vault.json');
    } finally {
      await _wipeStaging();
    }
  }

  Future<Uint8List> _sealCheck(Uint8List key) => _crypto.seal(
    key,
    Uint8List.fromList(utf8.encode(_checkPlain)),
    aad: Uint8List.fromList(utf8.encode(_checkAad)),
  );

  Future<void> _verifyCheck(Uint8List key, Uint8List check) async {
    try {
      final plain = await _crypto.open(
        key,
        check,
        aad: Uint8List.fromList(utf8.encode(_checkAad)),
      );
      if (utf8.decode(plain) == _checkPlain) {
        return;
      }
    } on VaultCryptoException {
      // fall through
    }
    throw const WrongPassphraseException();
  }

  Future<Uint8List> _deriveAndVerify(
    String passphrase,
    VaultHeader header,
  ) async {
    if (header.kdf != _crypto.kdf) {
      throw SyncException(
        'This vault uses KDF "${header.kdf}"; this build uses '
        '"${_crypto.kdf}". Use a matching Termiux version.',
      );
    }
    final key = await _crypto.deriveKey(passphrase, header.salt);
    await _verifyCheck(key, header.check);
    return key;
  }

  /// Makes this device a member of the vault. Existing local records are
  /// kept; the cursor starts empty, so the first sync merges both sides.
  Future<void> _adopt(SyncConfig cfg, VaultHeader h, Uint8List key) async {
    _key = key;
    _held = null;
    await stateStore.writeKey(key);
    _local = SyncLocalState()
      ..config = cfg
      ..vaultId = h.vaultId
      ..saltB64 = base64Encode(h.salt)
      ..generation = h.generation
      ..headerJson = h.encode();
    await stateStore.save(_local);
    _emit();
  }

  Future<void> _syncAfterSetup() async {
    try {
      await _runSync();
    } on SyncException {
      // Membership is saved; the error shows in [state].
    }
  }

  Future<Directory> _freshDir(String name) async {
    final d = Directory(p.join(stagingDir.path, name));
    if (await d.exists()) {
      await d.delete(recursive: true);
    }
    await d.create(recursive: true);
    return d;
  }

  Future<void> _wipeStaging() async {
    try {
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
    } on FileSystemException {
      // Wiped again next time.
    }
  }

  static String? _idOf(String name) {
    if (!name.endsWith('.bin')) {
      return null;
    }
    final id = name.substring(0, name.length - 4);
    return RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(id) ? id : null;
  }

  static String _hex(Uint8List b) =>
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  /// Runs [body] while no sync or setup step is running.
  Future<T> exclusive<T>(Future<T> Function() body) => _locked(body);

  Future<T> _locked<T>(Future<T> Function() body) {
    final result = _lock.then((_) => body());
    _lock = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

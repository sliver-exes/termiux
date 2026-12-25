import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/sync/backup_codec.dart';
import 'package:termiux/sync/backup_errors.dart';
import 'package:termiux/sync/backup_folder.dart';
import 'package:termiux/sync/rclone_remote.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/vault_sync_engine.dart';

enum BackupSchedule {
  off(null),
  daily(Duration(days: 1)),
  weekly(Duration(days: 7));

  const BackupSchedule(this.every);
  final Duration? every;
}

/// Where backups go and when. Device-local, never synced.
class BackupSettings {
  BackupSchedule schedule = BackupSchedule.daily;

  /// Automatic backups kept per destination.
  int keep = 30;

  /// Keeps [keep] in 1..365 so rotation never deletes everything or throws.
  static int clampKeep(int keep) => keep.clamp(1, 365);
  bool localEnabled = true;

  /// Chosen folder; null means the default place: Downloads/Termiux/backups
  /// on Android (MediaStore), [BackupService.defaultLocalDir] elsewhere.
  String? localDir;
  bool cloudEnabled = true;
  int? lastBackupAt;
  String? lastError;

  /// [BackupFix] name offered next to [lastError], if any.
  String? lastFix;
  String deviceName = '';

  /// Public data of the backup password (the key itself is in the
  /// [SecretStore]); null until one is set.
  String? pwKdf;
  String? pwSalt;
  String? pwCheck;
  String? pwId;

  Map<String, Object?> toJson() => {
    'schedule': schedule.name,
    'keep': keep,
    'localEnabled': localEnabled,
    'localDir': localDir,
    'cloudEnabled': cloudEnabled,
    'lastBackupAt': lastBackupAt,
    'lastError': lastError,
    'lastFix': lastFix,
    'deviceName': deviceName,
    'pwKdf': pwKdf,
    'pwSalt': pwSalt,
    'pwCheck': pwCheck,
    'pwId': pwId,
  };

  static BackupSettings fromJson(Map<String, Object?> j) {
    final s = BackupSettings();
    s.schedule = BackupSchedule.values.firstWhere(
      (e) => e.name == j['schedule'],
      orElse: () => BackupSchedule.daily,
    );
    s.keep = clampKeep((j['keep'] as num?)?.toInt() ?? 30);
    s.localEnabled = j['localEnabled'] as bool? ?? true;
    s.localDir = j['localDir'] as String?;
    s.cloudEnabled = j['cloudEnabled'] as bool? ?? true;
    s.lastBackupAt = (j['lastBackupAt'] as num?)?.toInt();
    s.lastError = j['lastError'] as String?;
    s.lastFix = j['lastFix'] as String?;
    s.deviceName = j['deviceName'] as String? ?? '';
    s.pwKdf = j['pwKdf'] as String?;
    s.pwSalt = j['pwSalt'] as String?;
    s.pwCheck = j['pwCheck'] as String?;
    s.pwId = j['pwId'] as String?;
    return s;
  }
}

class BackupSettingsStore {
  BackupSettingsStore(this.file);
  final File file;
  Future<void> _chain = Future<void>.value();

  /// Set when the last [load] found a settings file it could not read, to
  /// show to the user. The unreadable file is kept next to it as `*.corrupt`.
  String? loadError;

  Future<BackupSettings> load() async {
    loadError = null;
    if (!await file.exists()) {
      return BackupSettings();
    }
    try {
      return BackupSettings.fromJson(
        Map<String, Object?>.from(jsonDecode(await file.readAsString()) as Map),
      );
    } on Object catch (e) {
      // Never silently reset: the backup password's salt and check live here.
      var kept = '';
      if (e is FormatException || e is TypeError) {
        try {
          final copy = '${file.path}.${DateTime.now().millisecondsSinceEpoch}.corrupt';
          await file.rename(copy);
          kept = ' A copy was kept as ${p.basename(copy)}.';
        } on Object {
          // The error below still shows.
        }
      }
      loadError =
          'The backup settings could not be read, so defaults are in use. '
          'Set the backup password again if backups ask for it.$kept';
      return BackupSettings();
    }
  }

  /// Atomic (temp file + rename) and serialised, so two overlapping saves
  /// never share the temp file.
  Future<void> save(BackupSettings s) {
    final text = jsonEncode(s.toJson());
    final next = _chain.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(file.path);
    });
    _chain = next.catchError((Object _) {});
    return next;
  }
}

enum BackupSource { local, cloud }

/// A backup file found in a destination, with its public header.
class BackupInfo {
  const BackupInfo({
    required this.source,
    required this.name,
    required this.header,
    this.path,
  });
  final BackupSource source;
  final String name;
  final BackupHeader header;

  /// Local file path or content URI (local source only).
  final String? path;
  DateTime get created => DateTime.fromMillisecondsSinceEpoch(header.createdAt);
}

class BackupRunResult {
  const BackupRunResult({
    this.localPath,
    this.cloudPath,
    this.errors = const [],
  });
  final String? localPath;
  final String? cloudPath;
  final List<String> errors;
}

class ImportResult {
  const ImportResult({this.applied = 0, this.deleted = 0});
  final int applied;
  final int deleted;
}

/// Encrypted `.tvault` backups: scheduled and manual, local folder and/or the
/// rclone remote, rotation, listing, and restore (merge or replace).
///
/// Always encrypted: with the sync vault key when this device has a vault,
/// otherwise with a separate backup password (same KDF + seal API). With
/// neither, nothing is written. Backups are separate files named with a
/// timestamp, so a sync never overwrites them, and only `termiux-auto-*`
/// files are ever rotated away.
class BackupService {
  BackupService({
    required this.store,
    required this.engine,
    required this.settingsStore,
    required SecretStore secrets,
    required this.tempDir,
    Future<String> Function()? defaultLocalDir,
    VaultCrypto? crypto,
    int Function()? clock,
    bool? useMediaStore,
    MethodChannel? mediaStoreChannel,
    Future<Directory> Function()? mediaStoreTemp,
  }) : _secrets = secrets,
       _crypto = crypto ?? DartVaultCrypto(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       defaultLocalDir = defaultLocalDir ?? defaultLocalBackupDir,
       _useMediaStore = useMediaStore ?? Platform.isAndroid,
       _mediaStoreChannel = mediaStoreChannel,
       _mediaStoreTemp = mediaStoreTemp {
    _codec = BackupCodec(_crypto);
  }

  static const passwordSecretName = 'termiux.backup_key';
  static const _checkPlain = 'termiux-backup-ok';
  static const _checkAad = 'termiux-backup-check';

  final RecordStore store;
  final VaultSyncEngine engine;
  final BackupSettingsStore settingsStore;
  final Directory tempDir;
  final Future<String> Function() defaultLocalDir;
  final SecretStore _secrets;
  final VaultCrypto _crypto;
  final int Function() _clock;
  final bool _useMediaStore;
  final MethodChannel? _mediaStoreChannel;
  final Future<Directory> Function()? _mediaStoreTemp;
  late final BackupCodec _codec;

  BackupSettings settings = BackupSettings();
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Future<BackupRunResult?>? _running;

  /// Fires after settings or the last-backup status change.
  Stream<void> get changes => _changes.stream;

  Future<void> init() async {
    settings = await settingsStore.load();
    final loadError = settingsStore.loadError;
    if (loadError != null) {
      settings.lastError = loadError;
      settings.lastFix = null;
    }
    // Shared storage is not writable with dart:io under scoped storage: an
    // old "/storage/emulated/..." folder moves to the MediaStore default.
    // The app's own external folder (Android/data/...) stays valid.
    final dir = settings.localDir;
    if (_useMediaStore && dir != null && isSharedStoragePath(dir)) {
      settings.localDir = null;
      settings.lastError = null;
      settings.lastFix = null;
      await settingsStore.save(settings);
    }
    // A passphrase change makes a backup first, so it can never be lost.
    engine.beforePassphraseChange = () => runNow(forceLocal: true);
    _changes.add(null);
  }

  Future<void> update(void Function(BackupSettings s) change) async {
    change(settings);
    settings.keep = BackupSettings.clampKeep(settings.keep);
    await settingsStore.save(settings);
    _changes.add(null);
  }

  String get deviceName => settings.deviceName.isNotEmpty
      ? settings.deviceName
      : (Platform.isAndroid ? 'Android' : Platform.localHostname);

  /// Where local backups are written, for display.
  Future<String> localDirPath() async => (await _folder()).label;

  /// Back to the default place: Downloads/Termiux/backups on Android.
  Future<void> useDefaultFolder() => update((s) {
    s.localDir = null;
    s.lastError = null;
    s.lastFix = null;
  });

  /// The app-private folder (Android: app external files `/backups`).
  Future<void> usePrivateFolder() async {
    final dir = await privateLocalBackupDir();
    await update((s) {
      s.localDir = dir;
      s.lastError = null;
      s.lastFix = null;
    });
  }

  Future<BackupFolder> _folder() async {
    if (_useMediaStore && settings.localDir == null) {
      return MediaStoreBackupFolder(
        channel: _mediaStoreChannel,
        tempRoot: _mediaStoreTemp,
      );
    }
    return DirBackupFolder(
      Directory(settings.localDir ?? await defaultLocalDir()),
    );
  }

  FriendlyBackupError _friendly(Object e) =>
      friendlyBackupError(e, android: _useMediaStore);

  bool get cloudAvailable => engine.hasRemote;

  // ---- keys ---------------------------------------------------------------

  bool get hasBackupPassword => settings.pwSalt != null;

  /// Sets or replaces the local-only backup password. Existing backups keep
  /// the old password (their header names their own salt).
  Future<void> setBackupPassword(String password) async {
    final salt = await _crypto.randomBytes(16);
    final key = await _crypto.deriveKey(password, salt);
    final check = await _crypto.seal(
      key,
      Uint8List.fromList(utf8.encode(_checkPlain)),
      aad: Uint8List.fromList(utf8.encode(_checkAad)),
    );
    await _secrets.write(passwordSecretName, base64Encode(key));
    final pwId = _hex(await _crypto.randomBytes(8));
    await update((s) {
      s.pwKdf = _crypto.kdf;
      s.pwSalt = base64Encode(salt);
      s.pwCheck = base64Encode(check);
      s.pwId = pwId;
    });
  }

  Future<BackupKeyInfo?> _passwordKey() async {
    final text = await _secrets.read(passwordSecretName);
    if (text == null || text.isEmpty || settings.pwSalt == null) {
      return null;
    }
    return BackupKeyInfo(
      key: base64Decode(text),
      kdf: settings.pwKdf!,
      salt: base64Decode(settings.pwSalt!),
      check: base64Decode(settings.pwCheck!),
      keyId: settings.pwId!,
      kind: 'password',
    );
  }

  /// The vault key when there is a vault, else the backup password, else null.
  Future<BackupKeyInfo?> activeKey() async =>
      engine.vaultBackupKey ?? await _passwordKey();

  // ---- writing ------------------------------------------------------------

  Future<Uint8List> build() async {
    final key =
        await activeKey() ??
        (throw const SyncException(
          'Set a backup password first (backups are always encrypted).',
        ));
    return _codec.encode(
      key: key,
      records: store.all(),
      now: _clock(),
      device: deviceName,
    );
  }

  /// Runs a backup when the schedule says one is due. Never throws.
  Future<BackupRunResult?> runIfDue() async {
    final every = settings.schedule.every;
    if (every == null) {
      return null;
    }
    final last = settings.lastBackupAt;
    if (last != null && _clock() - last < every.inMilliseconds) {
      return null;
    }
    try {
      return await runNow();
    } on SyncException {
      return null; // recorded in settings.lastError
    } on Object {
      return null;
    }
  }

  /// Writes a backup to every enabled destination ([manual] ones are named
  /// `termiux-backup-*` and never rotated). With [forceLocal] and no
  /// destination enabled, the local folder is used anyway. Throws when
  /// nothing could be written.
  Future<BackupRunResult> runNow({
    bool manual = false,
    bool forceLocal = false,
  }) async {
    // Serial queue: each run starts after the previous one settles, and the
    // previous run's failure is not rethrown to this caller.
    final previous = _running;
    final run = (previous == null
        ? _runNow(manual: manual, forceLocal: forceLocal)
        : previous
              .then<void>((_) {}, onError: (Object _) {})
              .then((_) => _runNow(manual: manual, forceLocal: forceLocal)));
    _running = run;
    try {
      return (await run)!;
    } finally {
      if (identical(_running, run)) {
        _running = null;
      }
    }
  }

  Future<BackupRunResult?> _runNow({
    required bool manual,
    required bool forceLocal,
  }) async {
    var toLocal = settings.localEnabled;
    final toCloud = settings.cloudEnabled && cloudAvailable;
    if (!toLocal && !toCloud) {
      if (!forceLocal) {
        await _fail('No backup destination is enabled.');
      }
      toLocal = true;
    }
    final Uint8List bytes;
    try {
      bytes = await build();
    } on SyncException catch (e) {
      await _fail(e.message, fix: _friendly(e).fix?.name);
    }
    final stamp = _stamp(_clock());
    final dev = engine.store.deviceId.replaceAll('-', '');
    final base = manual
        ? 'termiux-backup-$stamp'
        : 'termiux-auto-$stamp-${dev.substring(0, dev.length < 8 ? dev.length : 8)}';
    final errors = <String>[];
    String? localPath;
    String? cloudPath;

    String? fix;
    if (toLocal) {
      try {
        final folder = await _folder();
        final name = _unique(
          base,
          {for (final f in await folder.list()) f.name},
        );
        localPath = await folder.write(name, bytes);
        if (!manual) {
          await _rotate(folder);
        }
      } on Object catch (e) {
        final f = _friendly(e);
        fix = f.fix?.name;
        errors.add('Local: ${f.message}');
      }
    }
    if (toCloud) {
      try {
        final cfg = engine.config!;
        final existing = <String>{
          for (final e
              in await engine.remote.lsjson('${cfg.base}/backups') ??
                  const <RemoteEntry>[])
            e.name,
        };
        final name = _unique(base, existing);
        await tempDir.create(recursive: true);
        final tmp = File(p.join(tempDir.path, name));
        await tmp.writeAsBytes(bytes, flush: true);
        try {
          cloudPath = '${cfg.base}/backups/$name';
          await engine.remote.copyTo(tmp.path, cloudPath);
        } finally {
          if (await tmp.exists()) {
            await tmp.delete();
          }
        }
        if (!manual) {
          await _rotateCloud(cfg.base);
        }
      } on Object catch (e) {
        cloudPath = null;
        errors.add('Cloud: ${e is SyncException ? e.message : e}');
      }
    }
    if (localPath == null && cloudPath == null) {
      await _fail(errors.join('; '), fix: fix);
    }
    await update((s) {
      s.lastBackupAt = _clock();
      s.lastError = errors.isEmpty ? null : errors.join('; ');
      s.lastFix = errors.isEmpty ? null : fix;
    });
    return BackupRunResult(
      localPath: localPath,
      cloudPath: cloudPath,
      errors: errors,
    );
  }

  Future<Never> _fail(String message, {String? fix}) async {
    await update((s) {
      s.lastError = message;
      s.lastFix = fix;
    });
    throw SyncException(message);
  }

  static bool _isAuto(String name) =>
      name.startsWith('termiux-auto-') && name.endsWith('.tvault');

  /// Deletes the oldest `termiux-auto-*` backups beyond `keep`. Only the
  /// folder's own automatic files are listed, so manual ones stay.
  Future<void> _rotate(BackupFolder folder) async {
    final files = [
      for (final f in await folder.list(prefix: 'termiux-auto-'))
        if (_isAuto(f.name)) f,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final doomed = _oldest([for (final f in files) f.name]).toSet();
    for (final f in files) {
      if (doomed.contains(f.name)) await folder.delete(f);
    }
  }

  Future<void> _rotateCloud(String base) async {
    final names = [
      for (final e
          in await engine.remote.lsjson('$base/backups') ??
              const <RemoteEntry>[])
        if (_isAuto(e.name)) e.name,
    ]..sort();
    for (final n in _oldest(names)) {
      await engine.remote.deleteFile('$base/backups/$n');
    }
  }

  List<String> _oldest(List<String> sortedNames) =>
      sortedNames.length <= settings.keep
      ? const []
      : sortedNames.sublist(0, sortedNames.length - settings.keep);

  String _unique(String base, Set<String> existing) {
    var name = '$base.tvault';
    for (var i = 2; existing.contains(name); i++) {
      name = '$base-$i.tvault';
    }
    return name;
  }

  static String _stamp(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}-'
        '${two(d.hour)}${two(d.minute)}${two(d.second)}';
  }

  static String _hex(Uint8List b) =>
      b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  // ---- listing and restore --------------------------------------------------

  // The header is the second line; this is far more than it needs.
  static const _headBytes = 8192;

  /// Backups in the local folder and on the remote, newest first. Headers are
  /// read without decrypting anything.
  Future<List<BackupInfo>> list() async {
    final out = <BackupInfo>[];
    try {
      final folder = await _folder();
      for (final f in await folder.list(prefix: 'termiux-')) {
        if (!f.name.endsWith('.tvault')) continue;
        try {
          out.add(
            BackupInfo(
              source: BackupSource.local,
              name: f.name,
              path: f.ref,
              header: _codec.parse(await folder.read(f)).$1,
            ),
          );
        } on Object {
          continue; // not a readable backup
        }
      }
    } on Object {
      // Local folder unreadable: cloud ones are still listed.
    }
    if (cloudAvailable) {
      try {
        final cfg = engine.config!;
        for (final e
            in await engine.remote.lsjson('${cfg.base}/backups') ??
                const <RemoteEntry>[]) {
          if (!e.name.endsWith('.tvault')) continue;
          try {
            final text = await engine.remote.cat(
              '${cfg.base}/backups/${e.name}',
              head: _headBytes,
            );
            if (text == null) continue;
            out.add(
              BackupInfo(
                source: BackupSource.cloud,
                name: e.name,
                header: _codec.parseHeader(
                  Uint8List.fromList(utf8.encode(text)),
                ),
              ),
            );
          } on Object {
            continue;
          }
        }
      } on SyncException {
        // Cloud unreachable: local ones are still listed.
      }
    }
    out.sort((a, b) => b.header.createdAt.compareTo(a.header.createdAt));
    return out;
  }

  Future<Uint8List> read(BackupInfo info) async {
    if (info.source == BackupSource.local) {
      return (await _folder()).read(BackupFile(info.name, info.path!));
    }
    final text = await engine.remote.cat(
      '${engine.config!.base}/backups/${info.name}',
    );
    if (text == null) {
      throw const SyncException('That backup is no longer on the remote.');
    }
    return Uint8List.fromList(utf8.encode(text));
  }

  BackupHeader preview(Uint8List bytes) => _codec.parse(bytes).$1;

  Future<Uint8List> _keyFor(BackupHeader h, String? passphrase) async {
    final known = [engine.vaultBackupKey, await _passwordKey()];
    for (final k in known) {
      if (k != null &&
          k.kdf == h.kdf &&
          base64Encode(k.salt) == base64Encode(h.salt)) {
        return k.key;
      }
    }
    if (passphrase == null) {
      throw const BackupPassphraseRequired();
    }
    if (h.kdf != _crypto.kdf) {
      throw SyncException(
        'The backup uses KDF "${h.kdf}"; this build uses "${_crypto.kdf}".',
      );
    }
    final key = await _crypto.deriveKey(passphrase, h.salt);
    try {
      await _crypto.open(key, h.check, aad: _checkAadFor(h));
    } on VaultCryptoException {
      throw const WrongPassphraseException();
    }
    return key;
  }

  Uint8List _checkAadFor(BackupHeader h) => Uint8List.fromList(
    utf8.encode(h.keyKind == 'password' ? _checkAad : 'termiux-vault-check'),
  );

  /// Restores [bytes].
  ///
  /// Merge (default): adds missing and deleted items, newest wins, like a
  /// sync. Replace: makes this device match the backup, writing new versions
  /// (so it syncs); items not in the backup go to Recently Deleted. A replace
  /// that would delete many items throws [MassDeleteException] unless
  /// [confirmedMassDelete]. A backup from another key needs [passphrase]
  /// ([BackupPassphraseRequired] otherwise).
  Future<ImportResult> importBackup(
    Uint8List bytes, {
    String? passphrase,
    bool replace = false,
    bool confirmedMassDelete = false,
  }) async {
    final (header, sealed) = _codec.parse(bytes);
    final key = await _keyFor(header, passphrase);
    final records = await _codec.decrypt(key, sealed);
    final result = await engine.exclusive(() async {
      if (!replace) {
        return ImportResult(applied: (await store.merge(records)).length);
      }
      return _replace(records, confirmedMassDelete);
    });
    if (engine.isConfigured) {
      try {
        await engine.syncNow();
      } on Object {
        // The restore is safe locally; the error shows in the sync state.
      }
    }
    return result;
  }

  Future<ImportResult> _replace(List<SyncRecord> backup, bool confirmed) async {
    final byId = {for (final r in backup) r.id: r};
    final writes = <SyncRecord>[];
    final deletes = <String>[];
    for (final r in backup) {
      // A record type this build does not know cannot be written back as a
      // typed draft; the store keeps what it has.
      if (r.type == RecordType.unknown) continue;
      final local = store.get(r.id);
      if (r.deleted) {
        if (local != null && !local.deleted) deletes.add(r.id);
      } else if (local == null ||
          local.deleted ||
          !_deepEqual(local.data, r.data)) {
        writes.add(r);
      }
    }
    for (final l in store.all()) {
      if (l.type == RecordType.unknown) continue;
      if (!l.deleted && !byId.containsKey(l.id)) deletes.add(l.id);
    }
    final live = store.all().where((r) => !r.deleted).length;
    if (!confirmed && isMassDelete(deletes.length, live)) {
      throw MassDeleteException(deletes.length);
    }
    // One write: a failure cannot leave the vault half restored.
    await store.applyAll(
      upserts: [
        for (final r in writes) RecordDraft(r.type, r.data, id: r.id),
      ],
      deletes: deletes,
    );
    return ImportResult(applied: writes.length, deleted: deletes.length);
  }

  Future<void> dispose() => _changes.close();
}

/// Shared storage paths (`/storage/emulated/0/...`, `/sdcard/...`) that
/// dart:io cannot write on Android 10+. The app's own `Android/data` folder
/// is not one of them.
bool isSharedStoragePath(String path) =>
    (path.startsWith('/storage/emulated/') || path.startsWith('/sdcard')) &&
    !path.contains('/Android/data/');

/// The app-private backup folder: Android app external files `/backups`.
Future<String> privateLocalBackupDir() async {
  final dir =
      await getExternalStorageDirectory() ??
      await getApplicationDocumentsDirectory();
  return p.join(dir.path, 'backups');
}

/// Where local backups go when no folder was chosen and MediaStore is not
/// used: Linux `~/Documents/Termiux/backups` (Android falls back to the
/// app-private folder).
Future<String> defaultLocalBackupDir() async {
  if (Platform.isAndroid) return privateLocalBackupDir();
  final home = Platform.environment['HOME'] ?? '.';
  return p.join(home, 'Documents', 'Termiux', 'backups');
}

/// Structural equality for decoded JSON values, without re-encoding them.
bool _deepEqual(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_deepEqual(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEqual(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

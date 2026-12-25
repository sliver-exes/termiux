import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/sync/sync_models.dart';

/// Local-only sync bookkeeping (never uploaded): the chosen remote, what the
/// vault looked like when we joined, the cursor, and the last result. The
/// vault key lives in the [SecretStore], not in this file.
class SyncLocalState {
  SyncLocalState();

  SyncConfig? config;

  /// Set once this device holds the vault key.
  String? vaultId;
  String? saltB64;
  int generation = 0;

  /// Remote file signature per record id, as of the last time we fetched it.
  Map<String, String> remoteSigs = {};

  /// `recordStamp` of the version known to be on the remote, per id. A local
  /// record whose stamp differs is pending.
  Map<String, String> pushed = {};
  int? lastSyncAt;
  String? lastError;
  bool needsPassphrase = false;

  /// Last seen `vault.json` text, so backups can name the key offline.
  String? headerJson;

  /// Forget everything tied to a particular vault generation/remote.
  void resetCursor() {
    remoteSigs = {};
    pushed = {};
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'config': config?.toJson(),
    'vaultId': vaultId,
    'salt': saltB64,
    'generation': generation,
    'remoteSigs': remoteSigs,
    'pushed': pushed,
    'lastSyncAt': lastSyncAt,
    'lastError': lastError,
    'needsPassphrase': needsPassphrase,
    'header': headerJson,
  };

  static SyncLocalState fromJson(Map<String, Object?> j) {
    final s = SyncLocalState();
    final c = j['config'];
    if (c is Map) {
      s.config = SyncConfig.fromJson(Map<String, Object?>.from(c));
    }
    s.vaultId = j['vaultId'] as String?;
    s.saltB64 = j['salt'] as String?;
    s.generation = (j['generation'] as num?)?.toInt() ?? 0;
    s.remoteSigs = Map<String, String>.from(j['remoteSigs'] as Map? ?? {});
    s.pushed = Map<String, String>.from(j['pushed'] as Map? ?? {});
    s.lastSyncAt = (j['lastSyncAt'] as num?)?.toInt();
    s.lastError = j['lastError'] as String?;
    s.needsPassphrase = j['needsPassphrase'] as bool? ?? false;
    s.headerJson = j['header'] as String?;
    return s;
  }
}

class SyncStateStore {
  SyncStateStore({required this.file, required SecretStore secrets})
    : _secrets = secrets;

  static const keySecretName = 'termiux.sync_key';

  final File file;
  final SecretStore _secrets;
  Future<void> _chain = Future<void>.value();

  Future<SyncLocalState> load() async {
    if (!await file.exists()) {
      return SyncLocalState();
    }
    try {
      return SyncLocalState.fromJson(
        Map<String, Object?>.from(jsonDecode(await file.readAsString()) as Map),
      );
    } on Object {
      // The records are safe, but the remote choice and the vault membership
      // lived in this file. Keep a copy and report it: never turn sync off
      // without telling the user.
      try {
        await file.copy(corruptPath);
      } on Object {
        // The copy is a courtesy; the error state below is what matters.
      }
      return SyncLocalState()..lastError = corruptMessage;
    }
  }

  /// Where a damaged state file is kept.
  String get corruptPath => '${file.path}.corrupt';

  static const corruptMessage =
      'The sync settings file was damaged and has been reset. Choose the '
      'remote again and join the vault with your passphrase.';

  /// Atomic (temp file + rename) and serialised.
  Future<void> save(SyncLocalState state) {
    final text = jsonEncode(state.toJson());
    final next = _chain.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(file.path);
    });
    _chain = next.catchError((Object _) {});
    return next;
  }

  Future<Uint8List?> readKey() async {
    final text = await _secrets.read(keySecretName);
    return text == null || text.isEmpty ? null : base64Decode(text);
  }

  Future<void> writeKey(Uint8List key) =>
      _secrets.write(keySecretName, base64Encode(key));

  /// Drops the key and the state file; local records are untouched.
  Future<void> clear() async {
    await _secrets.write(keySecretName, '');
    if (await file.exists()) {
      await file.delete();
    }
  }
}

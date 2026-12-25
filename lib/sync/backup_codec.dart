import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/core/offload.dart';
import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/sync/sync_models.dart';

/// The key a backup is sealed with, plus the public data that lets a restore
/// re-derive it from a passphrase. [kind] is `vault` (the sync vault key) or
/// `password` (a separate backup password, for local-only use).
class BackupKeyInfo {
  const BackupKeyInfo({
    required this.key,
    required this.kdf,
    required this.salt,
    required this.check,
    required this.keyId,
    required this.kind,
  });
  final Uint8List key;
  final String kdf;
  final Uint8List salt;
  final Uint8List check;

  /// `vaultId` for a vault key, a random id for a backup password.
  final String keyId;
  final String kind;
}

/// `.tvault` file: three text lines.
///
/// 1. `TERMIUX-TVAULT-1`
/// 2. JSON header, readable without any key: `format, kdf, salt, check,
///    vaultId, keyKind, createdAt, device, count, counts{type: n}, deleted`
///    (KDF data is public by design; counts let a restore preview show what
///    is inside)
/// 3. base64 of `VaultCrypto.seal(key, json {"records":[...]})`,
///    AAD `termiux-backup`; tombstones (with their data) included.
class BackupHeader {
  const BackupHeader({
    required this.kdf,
    required this.salt,
    required this.check,
    required this.vaultId,
    required this.createdAt,
    required this.count,
    this.keyKind = 'vault',
    this.device = '',
    this.counts = const <String, int>{},
    this.deleted = 0,
  });
  final String kdf;
  final Uint8List salt;
  final Uint8List check;
  final String vaultId;
  final int createdAt;

  /// All records in the file, deleted ones included.
  final int count;
  final String keyKind;
  final String device;

  /// Live records by type name.
  final Map<String, int> counts;

  /// Tombstones in the file.
  final int deleted;
}

class BackupCodec {
  BackupCodec(this.crypto);
  final VaultCrypto crypto;

  static const magic = 'TERMIUX-TVAULT-1';
  static final _aad = Uint8List.fromList(utf8.encode('termiux-backup'));

  Future<Uint8List> encode({
    required BackupKeyInfo key,
    required Iterable<SyncRecord> records,
    required int now,
    required String device,
  }) async {
    final list = records.toList();
    final counts = <String, int>{};
    var deleted = 0;
    for (final r in list) {
      if (r.deleted) {
        deleted++;
      } else {
        counts[r.wireType] = (counts[r.wireType] ?? 0) + 1;
      }
    }
    final plain = await offload(_encodeBackupRecords, list, size: list.length * 400);
    final sealed = await crypto.seal(key.key, plain, aad: _aad);
    final header = jsonEncode({
      'format': 1,
      'kdf': key.kdf,
      'salt': base64Encode(key.salt),
      'check': base64Encode(key.check),
      'vaultId': key.keyId,
      'keyKind': key.kind,
      'createdAt': now,
      'device': device,
      'count': list.length,
      'counts': counts,
      'deleted': deleted,
    });
    return Uint8List.fromList(
      utf8.encode('$magic\n$header\n${base64Encode(sealed)}\n'),
    );
  }

  /// Splits a file into its header and sealed payload without any key.
  (BackupHeader, Uint8List) parse(Uint8List bytes) {
    final lines = utf8.decode(bytes, allowMalformed: true).split('\n');
    if (lines.length < 3) {
      throw const SyncException('Not a Termiux backup file.');
    }
    final header = _header(lines);
    try {
      return (header, base64Decode(lines[2].trim()));
    } on FormatException {
      throw const SyncException('The backup file is damaged.');
    }
  }

  /// The header of a file whose payload may be cut off: the first two lines
  /// are enough.
  BackupHeader parseHeader(Uint8List head) =>
      _header(utf8.decode(head, allowMalformed: true).split('\n'));

  BackupHeader _header(List<String> lines) {
    if (lines.length < 2 || lines[0].trim() != magic) {
      throw const SyncException('Not a Termiux backup file.');
    }
    try {
      final j = jsonDecode(lines[1]) as Map<String, Object?>;
      if (j['format'] != 1) {
        throw const SyncException('Unsupported backup format.');
      }
      return BackupHeader(
        kdf: j['kdf']! as String,
        salt: base64Decode(j['salt']! as String),
        check: base64Decode(j['check']! as String),
        vaultId: j['vaultId']! as String,
        createdAt: (j['createdAt']! as num).toInt(),
        count: (j['count']! as num).toInt(),
        keyKind: j['keyKind'] as String? ?? 'vault',
        device: j['device'] as String? ?? '',
        counts: {
          for (final e in (j['counts'] as Map? ?? const {}).entries)
            e.key as String: (e.value as num).toInt(),
        },
        deleted: (j['deleted'] as num?)?.toInt() ?? 0,
      );
    } on FormatException {
      throw const SyncException('The backup file is damaged.');
    } on TypeError {
      throw const SyncException('The backup file is damaged.');
    }
  }

  Future<List<SyncRecord>> decrypt(Uint8List key, Uint8List sealed) async {
    try {
      final plain = await crypto.open(key, sealed, aad: _aad);
      // Decoding a big vault runs off the UI isolate.
      return await offload(_decodeBackupRecords, plain, size: plain.length);
    } on VaultCryptoException {
      throw const WrongPassphraseException();
    }
  }
}

Uint8List _encodeBackupRecords(List<SyncRecord> list) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'records': [for (final r in list) r.toJson()],
    }),
  ),
);

List<SyncRecord> _decodeBackupRecords(Uint8List plain) {
  final json = jsonDecode(utf8.decode(plain)) as Map<String, Object?>;
  // A record that cannot be decoded is skipped; it never fails the restore.
  return decodeRecordList(json['records']! as List).records;
}

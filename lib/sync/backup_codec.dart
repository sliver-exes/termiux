import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/sync/sync_models.dart';

/// `.tvault` file: three text lines.
///
/// 1. `TERMIUX-TVAULT-1`
/// 2. JSON header: `format, kdf, salt, check, vaultId, createdAt, count`
///    (the same public KDF data as `vault.json`, no secrets)
/// 3. base64 of `VaultCrypto.seal(key, json {"records":[...]})`,
///    AAD `termiux-backup`; tombstones included.
class BackupHeader {
  const BackupHeader({
    required this.kdf,
    required this.salt,
    required this.check,
    required this.vaultId,
    required this.createdAt,
    required this.count,
  });
  final String kdf;
  final Uint8List salt;
  final Uint8List check;
  final String vaultId;
  final int createdAt;
  final int count;
}

class BackupCodec {
  BackupCodec(this.crypto);
  final VaultCrypto crypto;

  static const magic = 'TERMIUX-TVAULT-1';
  static final _aad = Uint8List.fromList(utf8.encode('termiux-backup'));

  Future<Uint8List> encode({
    required Uint8List key,
    required VaultHeader vault,
    required Iterable<SyncRecord> records,
    required int now,
  }) async {
    final list = records.toList();
    final sealed = await crypto.seal(
      key,
      Uint8List.fromList(
        utf8.encode(jsonEncode({'records': [for (final r in list) r.toJson()]})),
      ),
      aad: _aad,
    );
    final header = jsonEncode({
      'format': 1,
      'kdf': vault.kdf,
      'salt': base64Encode(vault.salt),
      'check': base64Encode(vault.check),
      'vaultId': vault.vaultId,
      'createdAt': now,
      'count': list.length,
    });
    return Uint8List.fromList(
      utf8.encode('$magic\n$header\n${base64Encode(sealed)}\n'),
    );
  }

  /// Splits a file into its header and sealed payload without any key.
  (BackupHeader, Uint8List) parse(Uint8List bytes) {
    final lines = utf8.decode(bytes, allowMalformed: true).split('\n');
    if (lines.length < 3 || lines[0].trim() != magic) {
      throw const SyncException('Not a Termiux backup file.');
    }
    try {
      final j = jsonDecode(lines[1]) as Map<String, Object?>;
      if (j['format'] != 1) {
        throw const SyncException('Unsupported backup format.');
      }
      return (
        BackupHeader(
          kdf: j['kdf']! as String,
          salt: base64Decode(j['salt']! as String),
          check: base64Decode(j['check']! as String),
          vaultId: j['vaultId']! as String,
          createdAt: (j['createdAt']! as num).toInt(),
          count: (j['count']! as num).toInt(),
        ),
        base64Decode(lines[2].trim()),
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
      final json = jsonDecode(utf8.decode(plain)) as Map<String, Object?>;
      return [
        for (final r in json['records']! as List)
          SyncRecord.fromJson(Map<String, Object?>.from(r as Map)),
      ];
    } on VaultCryptoException {
      throw const WrongPassphraseException();
    }
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/records/sync_record.dart';

/// Seals one [SyncRecord] for the remote. The AAD binds the ciphertext to its
/// file name and type: `utf8("<id>|<type>")`, so a file cannot be swapped for
/// another record's file or relabelled.
class RecordSealer {
  RecordSealer(this.crypto);
  final VaultCrypto crypto;

  static Uint8List aad(String id, RecordType type) => _aad(id, type.name);

  static Uint8List _aad(String id, String wireType) =>
      Uint8List.fromList(utf8.encode('$id|$wireType'));

  Future<Uint8List> seal(Uint8List key, SyncRecord r) => crypto.seal(
    key,
    Uint8List.fromList(utf8.encode(jsonEncode(r.toJson()))),
    aad: _aad(r.id, r.wireType),
  );

  /// Opens the file for [id]. The type is not stored in clear, so it is found
  /// by trying [hint] first, then the other types (AEAD rejects wrong ones).
  /// Returns null when nothing opens it (corrupt or foreign file).
  Future<SyncRecord?> open(
    Uint8List key,
    String id,
    Uint8List bytes, {
    RecordType? hint,
  }) async {
    final order = [
      if (hint != null && hint != RecordType.unknown) hint,
      for (final t in RecordType.values)
        if (t != hint && t != RecordType.unknown) t,
    ];
    for (final type in order) {
      try {
        final plain = await crypto.open(key, bytes, aad: aad(id, type));
        final record = SyncRecord.fromJson(
          Map<String, Object?>.from(jsonDecode(utf8.decode(plain)) as Map),
        );
        if (record.id == id && record.type == type) {
          return record;
        }
        return null;
      } on VaultCryptoException {
        continue;
      } on FormatException {
        return null;
      } on TypeError {
        return null;
      } on StateError {
        return null; // a record type this build does not know
      }
    }
    return null;
  }
}

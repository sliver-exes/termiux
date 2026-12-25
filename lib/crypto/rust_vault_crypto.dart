import 'dart:typed_data';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/src/rust/api/error.dart';
import 'package:termiux/src/rust/api/vault.dart' as rv;
import 'package:termiux/ssh/tx_error_message.dart';

/// [VaultCrypto] backed by the Rust core. Sealed format v2:
/// `0x02 | nonce(24) | ciphertext | tag(16)`, XChaCha20-Poly1305, with the
/// caller's AAD (the sync engine uses UTF-8 `"<id>|<type>"`). Keys come from
/// Argon2id (cost in [kdf]).
///
/// [open] also reads the old v1 format (`nonce(12) | ct | tag`, AES-256-GCM)
/// so existing store files stay readable; they are rewritten as v2 on the
/// next save.
class RustVaultCrypto implements VaultCrypto {
  RustVaultCrypto({
    this.memoryKib = 64 * 1024,
    this.iterations = 3,
    this.parallelism = 1,
  });

  /// Argon2id memory in KiB (default 64 MiB), passes and lanes.
  final int memoryKib;
  final int iterations;
  final int parallelism;

  static const _v2Byte = 0x02;

  final DartVaultCrypto _legacy = DartVaultCrypto();

  /// Every KDF parameter, so a vault header can be compared exactly.
  @override
  String get kdf => 'argon2id;m=$memoryKib;t=$iterations;p=$parallelism';

  @override
  Future<Uint8List> randomBytes(int length) async {
    try {
      return await rv.randomBytes(len: length);
    } on TxError catch (e) {
      throw VaultCryptoException(txErrorMessage(e));
    }
  }

  @override
  Future<Uint8List> seal(
    Uint8List key,
    Uint8List plain, {
    Uint8List? aad,
  }) async {
    try {
      return await rv.vaultSeal(
        key: key,
        plain: plain,
        aad: aad ?? Uint8List(0),
      );
    } on TxError catch (e) {
      throw VaultCryptoException(txErrorMessage(e));
    }
  }

  @override
  Future<Uint8List> open(
    Uint8List key,
    Uint8List sealed, {
    Uint8List? aad,
  }) async {
    // The format byte decides the path, so almost every record costs one
    // attempt. A v1 blob whose random nonce happens to start with 0x02 (1 in
    // 256) fails the v2 open and is then read by the legacy path, so no
    // existing record becomes unreadable. The format itself is unchanged.
    if (sealed.isNotEmpty && sealed[0] == _v2Byte) {
      try {
        return await rv.vaultOpen(
          key: key,
          sealed: sealed,
          aad: aad ?? Uint8List(0),
        );
      } on TxError {
        try {
          return await _legacy.open(key, sealed, aad: aad);
        } on VaultCryptoException {
          throw const VaultCryptoException('Wrong key or corrupted data');
        }
      }
    }
    return _legacy.open(key, sealed, aad: aad);
  }

  @override
  Future<Uint8List> deriveKey(String passphrase, Uint8List salt) async {
    try {
      return await rv.vaultDeriveKey(
        passphrase: passphrase,
        params: rv.KdfParams(
          mKib: memoryKib,
          t: iterations,
          p: parallelism,
          salt: salt,
        ),
      );
    } on TxError catch (e) {
      throw VaultCryptoException(txErrorMessage(e));
    }
  }
}

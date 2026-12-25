import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Authenticated encryption and key derivation for the vault (the local
/// record store and the synced copy). The app default is `RustVaultCrypto`
/// (sealed format v2, Argon2id; see ARCHITECTURE.md). [DartVaultCrypto] is
/// the test fake and reads/writes the old v1 format:
/// `nonce(12) | ciphertext | tag(16)`, AES-256-GCM.
abstract interface class VaultCrypto {
  static const keyLength = 32;
  static const nonceLength = 12;
  static const tagLength = 16;

  /// Async because the Rust implementation runs on the FRB worker pool.
  Future<Uint8List> randomBytes(int length);

  /// Seals [plain] under [key] (32 bytes). A fresh random nonce every call.
  Future<Uint8List> seal(Uint8List key, Uint8List plain, {Uint8List? aad});

  /// Opens data from [seal]. Throws [VaultCryptoException] on a wrong key or
  /// tampered data.
  Future<Uint8List> open(Uint8List key, Uint8List sealed, {Uint8List? aad});

  /// Derives a 32-byte key from a passphrase (sync passphrase). The Rust core
  /// uses Argon2id; the Dart fake uses PBKDF2-HMAC-SHA256, so the two are
  /// NOT interchangeable: record which [kdf] produced a key next to the salt.
  Future<Uint8List> deriveKey(String passphrase, Uint8List salt);

  /// Name of the KDF used by [deriveKey], for the vault header.
  String get kdf;
}

class VaultCryptoException implements Exception {
  const VaultCryptoException(this.message);
  final String message;
  @override
  String toString() => 'VaultCryptoException: $message';
}

class DartVaultCrypto implements VaultCrypto {
  DartVaultCrypto({this.pbkdf2Iterations = 210000});

  final int pbkdf2Iterations;
  final AesGcm _aes = AesGcm.with256bits();
  final Random _random = Random.secure();

  @override
  String get kdf => 'pbkdf2-hmac-sha256-$pbkdf2Iterations';

  @override
  Future<Uint8List> randomBytes(int length) async => Uint8List.fromList(
    List<int>.generate(length, (_) => _random.nextInt(256)),
  );

  @override
  Future<Uint8List> seal(
    Uint8List key,
    Uint8List plain, {
    Uint8List? aad,
  }) async {
    final box = await _aes.encrypt(
      plain,
      secretKey: SecretKey(key),
      nonce: await randomBytes(VaultCrypto.nonceLength),
      aad: aad ?? const <int>[],
    );
    return Uint8List.fromList(box.concatenation());
  }

  @override
  Future<Uint8List> open(
    Uint8List key,
    Uint8List sealed, {
    Uint8List? aad,
  }) async {
    if (sealed.length < VaultCrypto.nonceLength + VaultCrypto.tagLength) {
      throw const VaultCryptoException('Sealed data is too short');
    }
    try {
      final box = SecretBox.fromConcatenation(
        sealed,
        nonceLength: VaultCrypto.nonceLength,
        macLength: VaultCrypto.tagLength,
      );
      final plain = await _aes.decrypt(
        box,
        secretKey: SecretKey(key),
        aad: aad ?? const <int>[],
      );
      return Uint8List.fromList(plain);
    } on SecretBoxAuthenticationError {
      throw const VaultCryptoException('Wrong key or corrupted data');
    }
  }

  @override
  Future<Uint8List> deriveKey(String passphrase, Uint8List salt) async {
    final kdfAlg = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: pbkdf2Iterations,
      bits: 256,
    );
    final key = await kdfAlg.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    return Uint8List.fromList(await key.extractBytes());
  }
}

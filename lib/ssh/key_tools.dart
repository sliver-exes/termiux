import 'package:termiux/src/rust/api/error.dart';
import 'package:termiux/src/rust/api/keys.dart' as rk;
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/ssh/tx_error_message.dart';

enum GeneratedKeyKind { ed25519, rsa4096 }

class KeyInfo {
  const KeyInfo({
    required this.privateOpenssh,
    required this.publicOpenssh,
    required this.fingerprint,
    required this.keyType,
    required this.comment,
    required this.encrypted,
  });

  /// OpenSSH private key text (decrypted for imports).
  final String privateOpenssh;

  /// One authorized_keys line.
  final String publicOpenssh;

  /// `SHA256:<base64>`.
  final String fingerprint;
  final String keyType;
  final String comment;
  final bool encrypted;
}

/// Key generation and import (Rust, ssh-key crate).
class KeyTools {
  const KeyTools._();

  static KeyInfo _info(rk.KeyPairInfo k) => KeyInfo(
    privateOpenssh: k.privateOpenssh,
    publicOpenssh: k.publicOpenssh,
    fingerprint: k.fingerprint,
    keyType: k.keyType,
    comment: k.comment,
    encrypted: k.encrypted,
  );

  static Future<KeyInfo> generate(
    GeneratedKeyKind kind, {
    String comment = '',
    String? passphrase,
  }) async {
    try {
      return _info(
        await rk.generateKey(
          kind: kind == GeneratedKeyKind.ed25519
              ? rk.KeyKind.ed25519
              : rk.KeyKind.rsa4096,
          comment: comment,
          passphrase: passphrase,
        ),
      );
    } on TxError catch (e) {
      throw SshException(txErrorMessage(e));
    }
  }

  /// Imports OpenSSH or PEM text. Throws [SshKeyPassphraseException] when the
  /// key is encrypted and [passphrase] is missing or wrong.
  static Future<KeyInfo> import(String text, {String? passphrase}) async {
    try {
      return _info(await rk.importKey(data: text, passphrase: passphrase));
    } on TxError_PassphraseRequired {
      throw const SshKeyPassphraseException(wrong: false);
    } on TxError_WrongPassphrase {
      throw const SshKeyPassphraseException(wrong: true);
    } on TxError catch (e) {
      throw SshException(txErrorMessage(e));
    }
  }

  static Future<String> fingerprintOfPublic(String publicOpenssh) =>
      rk.fingerprintOfPublic(publicOpenssh: publicOpenssh);
}

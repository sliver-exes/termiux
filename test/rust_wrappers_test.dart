import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/crypto/rust_vault_crypto.dart';
import 'package:termiux/src/rust/api/error.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/rust_ssh_connector.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/ssh/tx_error_message.dart';

void main() {
  group('mapTxError', () {
    test('auth and host key', () {
      expect(mapTxError(const TxError.authFailed()), isA<SshAuthFailed>());
      final e = mapTxError(
        const TxError.hostKeyRejected(
          host: 'h',
          port: 22,
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:x',
        ),
      );
      expect(e, isA<SshHostKeyRejected>());
      expect((e as SshHostKeyRejected).info.fingerprint, 'SHA256:x');
    });

    test('passphrase errors are distinguished', () {
      final a = mapTxError(const TxError.passphraseRequired());
      final b = mapTxError(const TxError.wrongPassphrase());
      expect((a as SshKeyPassphraseException).wrong, isFalse);
      expect((b as SshKeyPassphraseException).wrong, isTrue);
    });

    test('transfer errors are typed', () {
      final u = mapTxError(const TxError.destUnreachable(host: 'b', port: 22));
      expect(u, isA<TransferDestUnreachable>());
      expect(
        mapTxError(const TxError.missingTool('rsync')),
        isA<TransferMissingTool>(),
      );
      expect(mapTxError(const TxError.cancelled()), isA<TransferCancelled>());
      expect(mapTxError(const TxError.transfer('x')), isA<TransferFailed>());
    });
  });

  test('RustVaultCrypto kdf string carries every parameter', () {
    expect(RustVaultCrypto().kdf, 'argon2id;m=65536;t=3;p=1');
    expect(
      RustVaultCrypto(memoryKib: 1024, iterations: 2, parallelism: 4).kdf,
      'argon2id;m=1024;t=2;p=4',
    );
  });

  group('txErrorMessage', () {
    test('matches the Rust Display text, not the debug string', () {
      expect(txErrorMessage(const TxError.authFailed()), 'Authentication failed');
      expect(txErrorMessage(const TxError.sftp('no such file')), 'SFTP error: no such file');
      expect(txErrorMessage(const TxError.cancelled()), 'Cancelled');
    });
  });
}

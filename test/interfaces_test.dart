import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/crypto/vault_crypto.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/testing/fakes.dart';

void main() {
  group('VaultCrypto (Dart default)', () {
    final crypto = DartVaultCrypto(pbkdf2Iterations: 1000);
    final key = Uint8List.fromList(List.generate(32, (i) => i));
    final plain = Uint8List.fromList(utf8.encode('hello vault'));

    test('seal/open round trip, random nonce, format length', () async {
      final a = await crypto.seal(key, plain);
      final b = await crypto.seal(key, plain);
      expect(a, isNot(b));
      expect(a.length, 12 + plain.length + 16);
      expect(await crypto.open(key, a), plain);
    });

    test('wrong key, tamper and wrong aad fail', () async {
      final sealed = await crypto.seal(
        key,
        plain,
        aad: Uint8List.fromList([1]),
      );
      final other = Uint8List.fromList(List.filled(32, 9));
      await expectLater(
        crypto.open(other, sealed, aad: Uint8List.fromList([1])),
        throwsA(isA<VaultCryptoException>()),
      );
      await expectLater(
        crypto.open(key, sealed),
        throwsA(isA<VaultCryptoException>()),
      );
      final bad = Uint8List.fromList(sealed)..[14] ^= 1;
      await expectLater(
        crypto.open(key, bad, aad: Uint8List.fromList([1])),
        throwsA(isA<VaultCryptoException>()),
      );
      await expectLater(
        crypto.open(key, Uint8List(5)),
        throwsA(isA<VaultCryptoException>()),
      );
    });

    test('deriveKey is deterministic per salt', () async {
      final salt = Uint8List.fromList([1, 2, 3, 4]);
      final k1 = await crypto.deriveKey('pw', salt);
      expect(k1, hasLength(32));
      expect(await crypto.deriveKey('pw', salt), k1);
      expect(await crypto.deriveKey('pw2', salt), isNot(k1));
      expect(crypto.kdf, startsWith('pbkdf2'));
    });

    test('RecordStore accepts any VaultCrypto', () async {
      final dir = Directory.systemTemp.createTempSync('termiux_crypto_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final s = RecordStore(
        file: File('${dir.path}/s'),
        secrets: MemorySecretStore(),
        crypto: crypto,
      );
      await s.open();
      await s.upsert(RecordType.host, {'a': 1});
      expect(s.query(RecordType.host), hasLength(1));
    });
  });

  group('FakeSshConnector', () {
    test('connects, verifies host key, opens shell and sftp', () async {
      final ssh = FakeSshConnector(validUser: 'root');
      HostKeyInfo? seen;
      final conn = await ssh.connect(
        const SshTarget(host: 'h', port: 2200),
        const SshCredentials(username: 'root', password: 'secret'),
        verifyHostKey: (i) {
          seen = i;
          return true;
        },
      );
      expect(seen!.hostPort, 'h:2200');
      final shell = await conn.openShell(cols: 100, rows: 30);
      shell.write(Uint8List.fromList(utf8.encode('ls\r')));
      expect((shell as FakeTerminalSession).writtenText, 'ls\r');
      expect(shell.resizes.first, (100, 30));
      expect(await conn.openSftp(), isA<SftpClient>());
    });

    test('bad password and rejected key map to typed errors', () async {
      final ssh = FakeSshConnector();
      await expectLater(
        ssh.connect(
          const SshTarget(host: 'h'),
          const SshCredentials(username: 'u', password: 'nope'),
          verifyHostKey: (_) => true,
        ),
        throwsA(isA<SshAuthFailed>()),
      );
      await expectLater(
        ssh.connect(
          const SshTarget(host: 'h'),
          const SshCredentials(username: 'u', password: 'secret'),
          verifyHostKey: (_) => false,
        ),
        throwsA(isA<SshHostKeyRejected>()),
      );
    });

    test('null verifier rejects every key', () async {
      await expectLater(
        FakeSshConnector().connect(
          const SshTarget(host: 'h'),
          const SshCredentials(username: 'u', password: 'secret'),
        ),
        throwsA(isA<SshHostKeyRejected>()),
      );
    });

    test('UnavailableSshConnector says so', () async {
      await expectLater(
        const UnavailableSshConnector().connect(
          const SshTarget(host: 'h'),
          const SshCredentials(username: 'u'),
        ),
        throwsA(isA<SshUnavailable>()),
      );
    });
  });

  group('InMemorySftpClient', () {
    test('mkdir, write, list, stat, read, rename, remove', () async {
      final c = InMemorySftpClient();
      await c.mkdir('/docs');
      var progress = 0;
      await c.write(
        '/docs/a.txt',
        Stream.fromIterable([
          [1, 2],
          [3],
        ]),
        onProgress: (n) => progress = n,
      );
      expect(progress, 3);
      final entries = await c.list('/');
      expect(entries.single.name, 'docs');
      expect(entries.single.isDirectory, isTrue);
      expect((await c.list('/docs')).single.size, 3);
      expect((await c.stat('/docs/a.txt')).size, 3);
      expect(await c.read('/docs/a.txt', offset: 1).first, [2, 3]);
      await c.rename('/docs/a.txt', '/docs/b.txt');
      await expectLater(c.stat('/docs/a.txt'), throwsA(isA<SftpException>()));
      await c.remove('/docs/b.txt');
      await c.remove('/docs');
      expect(await c.list('/'), isEmpty);
      await expectLater(c.list('/missing'), throwsA(isA<SftpException>()));
    });
  });

  test('FakeSshConnector + TOFU together', () async {
    final dir = Directory.systemTemp.createTempSync('termiux_tofu_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = RecordStore(
      file: File('${dir.path}/s'),
      secrets: MemorySecretStore(),
    );
    await store.open();
    final known = RecordRepository<KnownHost>(
      store,
      RecordType.knownhost,
      KnownHost.fromRecord,
    );
    final verifier = TofuHostKeyVerifier(known, (_, _) => true);
    final ssh = FakeSshConnector();
    await ssh.connect(
      const SshTarget(host: 'h'),
      const SshCredentials(username: 'u', password: 'secret'),
      verifyHostKey: verifier.call,
    );
    expect(known.list().single.fingerprint, 'SHA256:fakefingerprint');
  });
}

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/models/record_model.dart';
import 'package:termiux/data/records/sync_record.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/ssh/credential_resolver.dart';
import 'package:termiux/ssh/ssh_connector.dart';

SyncRecord rec(RecordType t, Map<String, Object?> data) =>
    SyncRecord(id: 'id1', type: t, updatedAt: 1, deviceId: 'd', data: data);

void main() {
  late Directory dir;
  late RecordStore store;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('termiux_repo_');
    store = RecordStore(
      file: File('${dir.path}/s.store'),
      secrets: MemorySecretStore(),
    );
    await store.open();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('Host round trips every field', () {
    const host = Host(
      id: 'id1',
      label: 'web',
      address: '10.0.0.5',
      port: 2222,
      username: 'root',
      auth: AuthRef.identity('ident'),
      groupId: 'g',
      tags: ['prod', 'eu'],
      jumpHostId: 'j',
      osId: 'ubuntu',
      keepAlive: Duration(seconds: 12),
    );
    final back = Host.fromRecord(rec(RecordType.host, host.toData()));
    expect(back.toData(), host.toData());
    expect(back.auth!.kind, AuthKind.identity);
    expect(back.auth!.refId, 'ident');
    expect(back.keepAlive, const Duration(seconds: 12));
  });

  test('Host defaults and missing fields', () {
    final h = Host.fromRecord(rec(RecordType.host, {}));
    expect(h.port, 22);
    expect(h.keepAlive, const Duration(seconds: 30));
    expect(h.auth, isNull);
    expect(h.tags, isEmpty);
  });

  test('every other model round trips', () {
    final cases = <(RecordType, Map<String, Object?>)>[
      (RecordType.group, const HostGroup(name: 'g', parentId: 'p').toData()),
      (
        RecordType.identity,
        const Identity(
          label: 'l',
          username: 'u',
          password: 'p',
          sshKeyId: 'k',
        ).toData(),
      ),
      (
        RecordType.sshkey,
        const SshKey(
          label: 'k',
          privateKeyPem: 'PEM',
          publicKey: 'ssh-ed25519 AAA',
          passphrase: 'pp',
          algorithm: 'ed25519',
        ).toData(),
      ),
      (
        RecordType.snippet,
        const Snippet(label: 's', command: 'ls', tags: ['t']).toData(),
      ),
      (
        RecordType.forward,
        const PortForward(
          label: 'f',
          hostId: 'h',
          kind: ForwardKind.remote,
          bindPort: 8080,
          destHost: 'x',
          destPort: 80,
        ).toData(),
      ),
      (
        RecordType.knownhost,
        const KnownHost(
          hostPort: 'h:22',
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:abc',
        ).toData(),
      ),
      (RecordType.setting, const AppSetting(key: 'k', value: [1, 2]).toData()),
    ];
    final builders = <RecordType, RecordModel Function(SyncRecord)>{
      RecordType.group: HostGroup.fromRecord,
      RecordType.identity: Identity.fromRecord,
      RecordType.sshkey: SshKey.fromRecord,
      RecordType.snippet: Snippet.fromRecord,
      RecordType.forward: PortForward.fromRecord,
      RecordType.knownhost: KnownHost.fromRecord,
      RecordType.setting: AppSetting.fromRecord,
    };
    for (final (type, data) in cases) {
      final model = builders[type]!(rec(type, data));
      expect(model.type, type);
      expect(model.toData(), data, reason: type.name);
    }
  });

  test('repository: save, get, list, delete, watch', () async {
    final repo = RecordRepository<Host>(
      store,
      RecordType.host,
      Host.fromRecord,
    );
    final lists = <int>[];
    final sub = repo.watch().listen((l) => lists.add(l.length));
    await Future<void>.delayed(Duration.zero); // initial snapshot

    final saved = await repo.save(const Host(label: 'a', address: 'a.example'));
    expect(saved.id, isNotEmpty);
    final edited = await repo.save(saved.copyWith(label: 'b'));
    expect(edited.id, saved.id);
    expect(repo.get(saved.id)!.label, 'b');
    expect(repo.list(), hasLength(1));

    await repo.delete(saved.id);
    expect(repo.get(saved.id), isNull);
    expect(repo.list(), isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(lists.first, 0);
    expect(lists, contains(1));
    expect(lists.last, 0);
    await sub.cancel();
  });

  test('repository: a merge of many records lists once', () async {
    final repo = RecordRepository<Host>(
      store,
      RecordType.host,
      Host.fromRecord,
    );
    final lists = <int>[];
    final sub = repo.watch().listen((l) => lists.add(l.length));
    await Future<void>.delayed(Duration.zero);

    await store.merge([
      for (var i = 0; i < 500; i++)
        SyncRecord(
          id: 'h$i',
          type: RecordType.host,
          updatedAt: 10 + i,
          deviceId: 'other',
          data: {'label': 'h$i', 'address': 'h$i.example'},
        ),
    ]);
    await Future<void>.delayed(Duration.zero);

    expect(lists.last, 500);
    expect(lists.length, lessThanOrEqualTo(3));
    await sub.cancel();
  });

  test('repository ignores records of another type', () async {
    final snippets = RecordRepository<Snippet>(
      store,
      RecordType.snippet,
      Snippet.fromRecord,
    );
    final hosts = RecordRepository<Host>(
      store,
      RecordType.host,
      Host.fromRecord,
    );
    final h = await hosts.save(const Host(label: 'a', address: 'a'));
    expect(snippets.get(h.id), isNull);
    expect(snippets.list(), isEmpty);
  });

  test('CredentialResolver: password, key, identity', () async {
    final identities = RecordRepository<Identity>(
      store,
      RecordType.identity,
      Identity.fromRecord,
    );
    final keys = RecordRepository<SshKey>(
      store,
      RecordType.sshkey,
      SshKey.fromRecord,
    );
    final r = CredentialResolver(identities: identities, keys: keys);
    final key = await keys.save(
      const SshKey(label: 'k', privateKeyPem: 'PEM', passphrase: 'pp'),
    );
    final ident = await identities.save(
      Identity(label: 'i', username: 'idu', password: 'ipw', sshKeyId: key.id),
    );

    final pw = r.resolve(
      const Host(
        label: 'h',
        address: 'a',
        username: 'u',
        auth: AuthRef.password('secret'),
      ),
    );
    expect((pw.username, pw.password, pw.privateKeyPem), ('u', 'secret', null));

    final k = r.resolve(
      Host(label: 'h', address: 'a', username: 'u', auth: AuthRef.key(key.id)),
    );
    expect((k.privateKeyPem, k.passphrase, k.password), ('PEM', 'pp', null));

    final i = r.resolve(
      Host(label: 'h', address: 'a', auth: AuthRef.identity(ident.id)),
    );
    expect((i.username, i.password, i.privateKeyPem), ('idu', 'ipw', 'PEM'));

    final typed = r.resolve(
      const Host(label: 'h', address: 'a', username: 'u'),
      passwordOverride: 'typed',
    );
    expect(typed.password, 'typed');
  });

  test('TOFU verifier: first use, same key, changed key', () async {
    final known = RecordRepository<KnownHost>(
      store,
      RecordType.knownhost,
      KnownHost.fromRecord,
    );
    final asked = <KnownHost?>[];
    var answer = true;
    final verify = TofuHostKeyVerifier(known, (info, previous) {
      asked.add(previous);
      return answer;
    });
    const key1 = HostKeyInfo(
      host: 'h',
      port: 22,
      keyType: 'ssh-ed25519',
      fingerprint: 'SHA256:one',
    );
    const key2 = HostKeyInfo(
      host: 'h',
      port: 22,
      keyType: 'ssh-ed25519',
      fingerprint: 'SHA256:two',
    );

    expect(await verify(key1), isTrue); // asked, saved
    expect(asked, [null]);
    expect(await verify(key1), isTrue); // known, silent
    expect(asked, hasLength(1));

    answer = false;
    expect(await verify(key2), isFalse); // changed, user says no
    expect(asked.last!.fingerprint, 'SHA256:one');
    expect(known.list().single.fingerprint, 'SHA256:one');

    answer = true;
    expect(await verify(key2), isTrue);
    expect(known.list(), hasLength(1)); // replaced, not duplicated
    expect(known.list().single.fingerprint, 'SHA256:two');
  });

  group('TOFU verifier host-key policy', () {
    late RecordRepository<KnownHost> known;
    final asked = <KnownHost?>[];
    var answer = true;
    late TofuHostKeyVerifier verify;

    HostKeyInfo key(String type, String fp, {String host = 'h'}) =>
        HostKeyInfo(host: host, port: 22, keyType: type, fingerprint: fp);

    setUp(() async {
      known = RecordRepository<KnownHost>(
        store,
        RecordType.knownhost,
        KnownHost.fromRecord,
      );
      asked.clear();
      answer = true;
      verify = TofuHostKeyVerifier(known, (info, previous) {
        asked.add(previous);
        return answer;
      });
      await known.save(
        const KnownHost(
          id: '',
          hostPort: 'trusted:22',
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:ed',
        ),
      );
    });

    test('parallel unknown-host connects prompt once and save once', () async {
      var prompts = 0;
      final gate = Completer<bool>();
      TofuHostKeyVerifier mk() => TofuHostKeyVerifier(known, (_, _) {
        prompts++;
        return gate.future;
      });
      final info = key('ssh-ed25519', 'SHA256:new', host: 'fresh');
      final a = mk()(info);
      final b = mk()(info);
      await Future<void>.delayed(Duration.zero);
      gate.complete(true);
      expect(await a, isTrue);
      expect(await b, isTrue);
      expect(prompts, 1);
      expect(known.list().where((k) => k.hostPort == 'fresh:22'), hasLength(1));
    });

    test('same key is accepted silently', () async {
      expect(
        await verify(key('ssh-ed25519', 'SHA256:ed', host: 'trusted')),
        isTrue,
      );
      expect(asked, isEmpty);
    });

    test('changed fingerprint, same type: mismatch', () async {
      answer = false;
      expect(
        await verify(key('ssh-ed25519', 'SHA256:x', host: 'trusted')),
        isFalse,
      );
      expect(asked.single!.fingerprint, 'SHA256:ed');
    });

    test('different key type for a known host is a mismatch', () async {
      answer = false;
      expect(
        await verify(key('ssh-rsa', 'SHA256:rsa', host: 'trusted')),
        isFalse,
      );
      expect(asked, hasLength(1));
      expect(asked.single, isNotNull);
      expect(asked.single!.keyType, 'ssh-ed25519');
    });

    test('unknown host is a new-host prompt', () async {
      expect(await verify(key('ssh-ed25519', 'SHA256:n', host: 'new')), isTrue);
      expect(asked, [null]);
    });

    test('rejected answers are not saved', () async {
      answer = false;
      await verify(key('ssh-rsa', 'SHA256:rsa', host: 'trusted'));
      await verify(key('ssh-ed25519', 'SHA256:n', host: 'new'));
      final all = known.list();
      expect(all, hasLength(1));
      expect(all.single.fingerprint, 'SHA256:ed');
    });

    test('accepted replacement supersedes older records of the host', () async {
      expect(
        await verify(key('ssh-rsa', 'SHA256:rsa', host: 'trusted')),
        isTrue,
      );
      final all = known.list();
      expect(all.single.keyType, 'ssh-rsa');
    });
  });
}

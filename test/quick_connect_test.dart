import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/quick_connect.dart';

void main() {
  QuickTarget t(String h, [String u = '', int p = 22]) =>
      QuickTarget(host: h, username: u, port: p);

  test('ssh command forms', () {
    expect(
      parseQuickConnect('ssh root@10.0.0.1 -p 2222'),
      t('10.0.0.1', 'root', 2222),
    );
    expect(
      parseQuickConnect('ssh -p 2222 root@10.0.0.1'),
      t('10.0.0.1', 'root', 2222),
    );
    expect(
      parseQuickConnect('ssh -p2222 me@box.example.com'),
      t('box.example.com', 'me', 2222),
    );
    expect(parseQuickConnect('ssh me@box'), t('box', 'me'));
    expect(parseQuickConnect('  ssh   host  '), t('host'));
    expect(parseQuickConnect('ssh://me@host:2200'), t('host', 'me', 2200));
  });

  test('short forms', () {
    expect(parseQuickConnect('user@host:2222'), t('host', 'user', 2222));
    expect(parseQuickConnect('host:2222'), t('host', '', 2222));
    expect(parseQuickConnect('192.168.1.5'), t('192.168.1.5'));
    expect(parseQuickConnect('my-host.local'), t('my-host.local'));
  });

  test('ipv6', () {
    expect(parseQuickConnect('[::1]:2222'), t('::1', '', 2222));
    expect(parseQuickConnect('ssh me@[fe80::1]'), t('fe80::1', 'me'));
  });

  test('rejects bad input', () {
    for (final bad in [
      '',
      '   ',
      'ssh',
      'ssh -p',
      'ssh -p abc host',
      'host:0',
      'host:70000',
      'two words',
      '@host',
      'a@',
      '-bad host',
      'ssh -o X=1 host',
      'ho st',
      '[::1',
      'host:',
    ]) {
      expect(parseQuickConnect(bad), isNull, reason: bad);
    }
  });
}

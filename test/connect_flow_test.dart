import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/connect/connect_controller.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

Host _host(String pw) => Host(
  label: 'web-1',
  address: '10.0.0.1',
  username: 'root',
  auth: AuthRef.password(pw),
);

Future<void> _launch(WidgetTester tester, Host host) async {
  await tester.pumpWidget(launcher((c) => startConnect(c, host)));
  await tester.tap(find.byKey(const Key('launch')));
  await settle(tester);
}

void main() {
  testWidgets(
    'first use: shows fingerprint, Trust saves it and opens the terminal tab',
    (tester) async {
      final env = await buildEnv(tester, hosts: [_host('secret')]);
      await _launch(tester, hostsOut.first);

      expect(find.byKey(const Key('hostKeyFirstUse')), findsOneWidget);
      expect(find.text('SHA256:abc123'), findsOneWidget);
      expect(
        find.byKey(const Key('connectStep_hostKey_active')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('hostKeyTrust')));
      await settle(tester);

      expect(find.byType(TerminalTabsScreen), findsOneWidget);
      expect(
        env.services.knownHosts.list().single.fingerprint,
        'SHA256:abc123',
      );
      expect(SessionManager.instance.terminals, hasLength(1));
      // OS detection stored on the host record.
      final saved = env.services.hosts.get(hostsOut.first.id)!;
      expect(saved.osId, 'ubuntu');
      expect(saved.prettyName, 'Ubuntu 24.04 LTS');
    },
  );

  testWidgets('first use: Cancel blocks the connection and saves nothing', (
    tester,
  ) async {
    final env = await buildEnv(tester, hosts: [_host('secret')]);
    await _launch(tester, hostsOut.first);

    await tester.tap(find.byKey(const Key('hostKeyCancel')));
    await settle(tester);

    expect(find.byKey(const Key('connectError')), findsOneWidget);
    expect(find.byKey(const Key('connectStartOver')), findsOneWidget);
    expect(env.services.knownHosts.list(), isEmpty);
    expect(find.byType(TerminalTabsScreen), findsNothing);
  });

  testWidgets(
    'wrong password: red error, Start over asks again, then connects',
    (tester) async {
      final env = await buildEnv(
        tester,
        hosts: [_host('wrong')],
        known: [
          const KnownHost(
            hostPort: '10.0.0.1:22',
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:abc123',
          ),
        ],
      );
      await _launch(tester, hostsOut.first);

      expect(find.byKey(const Key('connectError')), findsOneWidget);
      expect(find.textContaining('Authentication failed'), findsOneWidget);
      expect(
        find.byKey(const Key('connectStep_authenticating_failed')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('connectStartOver')));
      await settle(tester);
      expect(find.byKey(const Key('secretField')), findsOneWidget);
      expect(find.text('Wrong password, try again'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('secretField')), 'secret');
      await tester.tap(find.byKey(const Key('secretSubmit')));
      await settle(tester);

      expect(find.byType(TerminalTabsScreen), findsOneWidget);
      expect(env.ssh.attempts, 2);
    },
  );

  testWidgets('host key mismatch is blocked by default, with a loud warning', (
    tester,
  ) async {
    final env = await buildEnv(
      tester,
      hosts: [_host('secret')],
      known: [
        const KnownHost(
          hostPort: '10.0.0.1:22',
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:OLDKEY',
        ),
      ],
    );
    await _launch(tester, hostsOut.first);

    expect(find.byKey(const Key('hostKeyMismatch')), findsOneWidget);
    expect(find.text('HOST KEY HAS CHANGED'), findsOneWidget);
    expect(find.byKey(const Key('hostKeyTrust')), findsNothing);

    await tester.tap(find.byKey(const Key('hostKeyBlock')));
    await settle(tester);

    expect(find.byKey(const Key('connectError')), findsOneWidget);
    expect(find.byType(TerminalTabsScreen), findsNothing);
    expect(env.services.knownHosts.list().single.fingerprint, 'SHA256:OLDKEY');
  });

  testWidgets('host key mismatch: Replace key needs a confirm, then connects', (
    tester,
  ) async {
    final env = await buildEnv(
      tester,
      hosts: [_host('secret')],
      known: [
        const KnownHost(
          hostPort: '10.0.0.1:22',
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:OLDKEY',
        ),
      ],
    );
    await _launch(tester, hostsOut.first);

    await tester.tap(find.byKey(const Key('hostKeyReplace')));
    await settle(tester);
    // Confirm dialog first: nothing replaced yet.
    expect(find.byKey(const Key('replaceConfirm')), findsOneWidget);
    expect(env.services.knownHosts.list().single.fingerprint, 'SHA256:OLDKEY');

    await tester.tap(find.byKey(const Key('replaceConfirm')));
    await settle(tester);

    expect(find.byType(TerminalTabsScreen), findsOneWidget);
    expect(env.services.knownHosts.list().single.fingerprint, 'SHA256:abc123');
  });

  group('jumpChain', () {
    Host? Function(String) at(Map<String, Host> all) => (id) => all[id];

    Host h(String id, [String? jump]) =>
        Host(id: id, label: id, address: '$id.example', jumpHostId: jump);

    test('lists the jump hosts outermost first', () {
      final all = {for (final x in [h('a'), h('b', 'a'), h('c', 'b')]) x.id: x};
      expect(jumpChain(at(all), all['c']!).map((x) => x.id), ['a', 'b']);
      expect(jumpChain(at(all), all['a']!), isEmpty);
    });

    test('a removed jump host fails instead of connecting directly', () {
      final all = {for (final x in [h('b', 'gone')]) x.id: x};
      expect(
        () => jumpChain(at(all), all['b']!),
        throwsA(isA<SshException>()),
      );
    });

    test('a loop fails', () {
      final all = {for (final x in [h('a', 'b'), h('b', 'a')]) x.id: x};
      expect(
        () => jumpChain(at(all), all['a']!),
        throwsA(isA<SshException>()),
      );
    });
  });
}

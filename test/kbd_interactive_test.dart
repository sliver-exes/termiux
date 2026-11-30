import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/hosts/host_dialogs.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

Host _host() => const Host(
  label: 'web-1',
  address: '10.0.0.1',
  username: 'root',
  auth: AuthRef.password('secret'),
);

const _known = KnownHost(
  hostPort: '10.0.0.1:22',
  keyType: 'ssh-ed25519',
  fingerprint: 'SHA256:abc123',
);

TextField _field(WidgetTester t, int i) =>
    t.widget<TextField>(find.byKey(Key('kbdField_$i')));

Future<void> _launch(WidgetTester tester) async {
  await tester.pumpWidget(launcher((c) => startConnect(c, hostsOut.first)));
  await tester.tap(find.byKey(const Key('launch')));
  await settle(tester);
}

void main() {
  testWidgets('prompts are shown (non-echo obscured), answers reach the server '
      'over several rounds', (tester) async {
    final ssh = Ui2Connector(
      kbdRounds: [
        [const KbdQuestion('Verification code: ')],
        [const KbdQuestion('Nickname: ', echo: true)],
      ],
      kbdExpected: ['123456', 'bob'],
    );
    await buildEnv(tester, ssh: ssh, hosts: [_host()], known: [_known]);
    await _launch(tester);

    expect(find.byKey(const Key('kbdSubmit')), findsOneWidget);
    expect(find.text('Verification code: '), findsOneWidget);
    expect(_field(tester, 0).obscureText, isTrue);
    await tester.enterText(find.byKey(const Key('kbdField_0')), '123456');
    await tester.tap(find.byKey(const Key('kbdSubmit')));
    await settle(tester);

    expect(find.text('Nickname: '), findsOneWidget);
    expect(_field(tester, 0).obscureText, isFalse);
    expect(_field(tester, 0).controller!.text, isEmpty);
    await tester.enterText(find.byKey(const Key('kbdField_0')), 'bob');
    await tester.tap(find.byKey(const Key('kbdSubmit')));
    await settle(tester);

    expect(find.byType(TerminalTabsScreen), findsOneWidget);
    expect(ssh.kbdAnswers, [
      ['123456'],
      ['bob'],
    ]);
  });

  testWidgets('cancel aborts the connect with an error', (tester) async {
    final ssh = Ui2Connector(
      kbdRounds: [
        [const KbdQuestion('Verification code: ')],
      ],
      kbdExpected: ['1'],
    );
    await buildEnv(tester, ssh: ssh, hosts: [_host()], known: [_known]);
    await _launch(tester);

    await tester.tap(find.text('Cancel'));
    await settle(tester);

    expect(find.byKey(const Key('connectError')), findsOneWidget);
    expect(find.byType(TerminalTabsScreen), findsNothing);
    expect(ssh.kbdAnswers, isEmpty);
  });

  test(
    'the handler gets the questions; the stored password is not sent',
    () async {
      final ssh = FakeSshConnector(
        kbdRounds: [
          [const KbdQuestion('Code: ')],
        ],
        kbdExpected: ['42'],
      );
      final asked = <List<KbdQuestion>>[];
      final c = await ssh.connect(
        const SshTarget(host: 'h', port: 22),
        const SshCredentials(username: 'u', password: 'secret'),
        verifyHostKey: (_) => true,
        keyboardInteractive: (n, i, q) {
          asked.add(q);
          return ['42'];
        },
      );
      expect(asked.single.single.text, 'Code: ');
      expect(ssh.kbdAnswers, [
        ['42'],
      ]);
      await c.close();
    },
  );

  test('no handler means cancel', () async {
    final ssh = FakeSshConnector(
      kbdRounds: [
        [const KbdQuestion('Code: ')],
      ],
      kbdExpected: ['42'],
    );
    expect(
      ssh.connect(
        const SshTarget(host: 'h', port: 22),
        const SshCredentials(username: 'u', password: 'secret'),
        verifyHostKey: (_) => true,
      ),
      throwsA(isA<SshException>()),
    );
  });

  testWidgets('legacy dialog: obscured fields, answers and cancel', (
    tester,
  ) async {
    List<String>? out = const ['unset'];
    await tester.pumpWidget(
      launcher(
        (c) async => out = await askKeyboardInteractiveDialog(
          c,
          'Login',
          'Enter code',
          const [KbdQuestion('Code: ')],
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('launch')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('kbdDialogField_0')))
          .obscureText,
      isTrue,
    );
    await tester.enterText(find.byKey(const Key('kbdDialogField_0')), '9');
    await tester.tap(find.byKey(const Key('kbdDialogSubmit')));
    await tester.pumpAndSettle();
    expect(out, ['9']);

    await tester.tap(find.byKey(const Key('launch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kbdDialogCancel')));
    await tester.pumpAndSettle();
    expect(out, isNull);
    await tester.pump(const Duration(seconds: 2));
  });
}

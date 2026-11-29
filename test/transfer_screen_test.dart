import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';

import 'support/ui2_support.dart';

Host _h(String name, String addr) => Host(
  label: name,
  address: addr,
  username: 'root',
  auth: const AuthRef.password('secret'),
);

HostConnector _connector(Ui2Connector ssh) => (ctx, h) async {
  final conn = await ssh.connect(
    SshTarget(host: h.address),
    const SshCredentials(username: 'root', password: 'secret'),
    verifyHostKey: (_) => true,
  );
  final s = SessionManager.instance.create(h, SessionKind.sftp);
  s.attach(conn, sftpClient: await conn.openSftp());
  return s;
};

Future<Ui2Env> _show(WidgetTester tester, {Object? transferError}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final env = await buildEnv(
    tester,
    ssh: Ui2Connector(transferError: transferError),
    hosts: [_h('src-box', '10.0.0.1'), _h('dst-box', '10.0.0.2')],
  );
  await tester.pumpWidget(
    wrap(
      TransferScreen(
        hosts: env.services.hosts.list(),
        connect: _connector(env.ssh),
      ),
    ),
  );
  await settle(tester, 2);
  return env;
}

Future<void> _pick(WidgetTester tester, String key, String label) async {
  await tester.tap(find.byKey(Key(key)));
  await settle(tester, 4);
  await tester.tap(find.text(label).last);
  await settle(tester, 4);
}

Future<void> _fill(WidgetTester tester) async {
  await _pick(tester, 'srcHost', 'src-box');
  await _pick(tester, 'dstHost', 'dst-box');
  await tester.enterText(find.byKey(const Key('srcPath')), '/readme.txt');
  await tester.enterText(find.byKey(const Key('dstPath')), '/data');
}

void main() {
  testWidgets('form shows the direct-transfer notice and validates input', (
    tester,
  ) async {
    await _show(tester);
    expect(
      find.text(
        'Data goes directly from source to destination; nothing passes through this phone.',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 2);
    expect(find.text('Choose a source host'), findsOneWidget);
    expect(find.text('Choose a destination host'), findsOneWidget);
    expect(find.text('Enter the source path'), findsOneWidget);
    expect(find.text('Enter the destination folder'), findsOneWidget);

    // Same host and same path is rejected too.
    await _pick(tester, 'srcHost', 'src-box');
    await _pick(tester, 'dstHost', 'src-box');
    await tester.enterText(find.byKey(const Key('srcPath')), '/x');
    await tester.enterText(find.byKey(const Key('dstPath')), '/x');
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 2);
    expect(find.text('Source and destination are the same'), findsOneWidget);
  });

  testWidgets('direct copy shows progress, then the result and key removal', (
    tester,
  ) async {
    final env = await _show(tester);
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    final transfer = env.ssh.connections.first.transfers.single;
    expect(find.byKey(const Key('transferProgress')), findsOneWidget);
    transfer.progressCtl.add(
      const ServerTransferProgress(
        bytes: 5,
        percent: 42,
        rate: '10MB/s',
        eta: '0:01',
      ),
    );
    await settle(tester, 2);
    expect(find.textContaining('42%'), findsOneWidget);

    transfer.resultCompleter.complete(
      const ServerTransferResult(tool: 'rsync', exitCode: 0, cleanupOk: true),
    );
    await settle(tester, 3);
    expect(find.text('Transfer complete'), findsOneWidget);
    expect(find.text('Temporary key removed'), findsOneWidget);
  });

  testWidgets('cancel stops the transfer and still reports key removal', (
    tester,
  ) async {
    final env = await _show(tester);
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    await tester.tap(find.byKey(const Key('cancelTransfer')));
    await settle(tester, 4);
    expect(env.ssh.connections.first.transfers.single.cancelled, isTrue);
    expect(find.text('Transfer cancelled'), findsWidgets);
    expect(find.text('Temporary key removed'), findsOneWidget);
  });

  testWidgets('unreachable destination offers the phone relay, which copies', (
    tester,
  ) async {
    final env = await _show(
      tester,
      transferError: TransferDestUnreachable('10.0.0.2', 22),
    );
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    expect(find.text('Direct transfer not possible'), findsOneWidget);
    expect(find.byKey(const Key('relayWarning')), findsOneWidget);
    expect(find.textContaining('mobile data'), findsOneWidget);

    await tester.tap(find.byKey(const Key('relayButton')));
    await settle(tester, 6);
    expect(find.text('Transfer complete'), findsOneWidget);
    final dest = env.ssh.connections[1].sftp;
    expect((await dest.stat('/data/readme.txt')).size, 2);
  });
}

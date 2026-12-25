import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';
import 'package:termiux/view/transfer/transfers.dart';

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

Future<Ui2Env> _show(
  WidgetTester tester, {
  Object? transferError,
  TransfersController? controller,
}) async {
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
        controller: controller,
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

TransfersController _controller() {
  return TransfersController(pollInterval: const Duration(hours: 1));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('form shows the direct-transfer notice and validates input', (
    tester,
  ) async {
    await _show(tester, controller: _controller());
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
    final c = _controller();
    final env = await _show(tester, controller: c);
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    final conn = env.ssh.connections.first;
    expect(conn.detachedStarts.single, [
      '/readme.txt',
      '->',
      '10.0.0.2',
      '/data',
    ]);
    expect(find.byKey(const Key('transferProgress')), findsOneWidget);
    expect(find.textContaining('40%'), findsOneWidget);
    expect(find.byKey(const Key('backgroundHint')), findsOneWidget);

    conn.detachedNext = const DetachedProgress(
      status: DetachedStatus.finished,
      exitCode: 0,
      percent: 100,
    );
    await c.pollOnce();
    await settle(tester, 3);
    expect(find.text('Transfer complete'), findsOneWidget);
    expect(find.text('Temporary key removed'), findsOneWidget);
    c.dispose();
  });

  testWidgets('leaving the screen keeps the copy running and listed', (
    tester,
  ) async {
    final c = _controller();
    final env = await _show(tester, controller: c);
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    final conn = env.ssh.connections.first;
    expect(conn.detachedCancelled, isEmpty);
    expect(c.records.single.isRunning, isTrue);
    expect(c.isWatched(c.records.single), isTrue);
    c.dispose();
  });

  testWidgets('cancel stops the copy and reports key removal', (tester) async {
    final c = _controller();
    final env = await _show(tester, controller: c);
    await _fill(tester);
    await tester.ensureVisible(find.byKey(const Key('startTransfer')));
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    final conn = env.ssh.connections.first;
    conn.detachedNext = const DetachedProgress(
      status: DetachedStatus.finished,
      exitCode: 143,
    );
    await tester.tap(find.byKey(const Key('cancelTransfer')));
    await settle(tester, 4);
    expect(conn.detachedCancelled, hasLength(1));
    expect(find.text('Transfer cancelled'), findsWidgets);
    expect(find.text('Temporary key removed'), findsOneWidget);
    c.dispose();
  });

  testWidgets('unreachable destination offers the phone relay, which copies', (
    tester,
  ) async {
    final env = await _show(
      tester,
      transferError: TransferDestUnreachable('10.0.0.2', 22),
      controller: _controller(),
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/sftp/dual_sftp_screen.dart';
import 'package:termiux/view/transfer/transfers.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';

import 'support/ui2_support.dart';

Host _h(String name, String addr) => Host(
  label: name,
  address: addr,
  username: 'root',
  auth: const AuthRef.password('secret'),
);

Future<AppSession?> Function(BuildContext, Host) _connector(
  Ui2Connector ssh,
) => (ctx, h) async {
  final conn = await ssh.connect(
    SshTarget(host: h.address),
    const SshCredentials(username: 'root', password: 'secret'),
    verifyHostKey: (_) => true,
  );
  final s = SessionManager.instance.create(h, SessionKind.sftp);
  s.attach(conn, sftpClient: await conn.openSftp());
  return s;
};

void main() {
  testWidgets('select in one pane, transfer to the other runs detached', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final env = await buildEnv(
      tester,
      ssh: Ui2Connector(),
      hosts: [_h('src-box', '10.0.0.1'), _h('dst-box', '10.0.0.2')],
    );
    final controller = TransfersController(
      pollInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(
      wrap(
        DualSftpScreen(
          hosts: env.services.hosts.list(),
          connect: _connector(env.ssh),
          controller: controller,
        ),
      ),
    );
    await settle(tester, 2);

    Future<void> pickHost(int pane, String label) async {
      await tester.tap(find.byKey(Key('paneHost$pane')));
      await settle(tester, 4);
      await tester.tap(find.byKey(Key('host-$label')));
      await settle(tester, 6);
    }

    await pickHost(0, 'src-box');
    final toggle = find.byKey(const Key('paneToggle'));
    await tester.tap(find.descendant(of: toggle, matching: find.text('Pane 2')));
    await settle(tester, 2);
    await pickHost(1, 'dst-box');
    await tester.tap(
      find.descendant(of: toggle, matching: find.text('src-box')),
    );
    await settle(tester, 2);

    expect(find.byKey(const Key('transferToOther')), findsNothing);
    await tester.tap(find.byKey(const Key('sel0-readme.txt')));
    await settle(tester, 2);
    await tester.tap(find.byKey(const Key('transferToOther')));
    await settle(tester, 4);
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);

    final src = env.ssh.connections.first;
    expect(src.detachedStarts.single, [
      '/readme.txt',
      '->',
      '10.0.0.2',
      '/',
    ]);
    expect(controller.records.single.job.tool, 'rsync');
    expect(controller.records.single.isRunning, isTrue);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('transfers list shows progress and cancel kills the remote pid', (
    tester,
  ) async {
    final env = await buildEnv(
      tester,
      ssh: Ui2Connector(),
      hosts: [_h('src-box', '10.0.0.1'), _h('dst-box', '10.0.0.2')],
    );
    final conn =
        await tester.runAsync(
              () => env.ssh.connect(
                const SshTarget(host: '10.0.0.1'),
                const SshCredentials(username: 'root', password: 'secret'),
                verifyHostKey: (_) => true,
              ),
            )
            as Ui2Connection;
    final controller = TransfersController(
      pollInterval: const Duration(hours: 1),
    );
    final r = TransferRecord(
      id: '1',
      srcHostId: 's',
      srcLabel: 'src-box',
      dstHostId: 'd',
      dstLabel: 'dst-box',
      dstAddress: '10.0.0.2',
      paths: const ['/data/big'],
      destPath: '/backup',
      job: const DetachedJob(
        tool: 'rsync',
        tmp: '/tmp/termiux-x',
        marker: 'termiux-temp-x',
        pid: 4242,
      ),
      startedAt: DateTime(2026),
    );
    await tester.runAsync(() => controller.add(r, source: conn));
    await settle(tester, 2);
    await tester.pumpWidget(
      wrap(TransfersScreen(controller: controller, hosts: const [])),
    );
    await settle(tester, 2);
    expect(find.textContaining('40%'), findsWidgets);

    await tester.tap(find.byKey(const Key('cancel-1')));
    await settle(tester, 12);
    expect(conn.detachedCancelled.single.pid, 4242);

    conn.detachedNext = const DetachedProgress(
      status: DetachedStatus.finished,
      exitCode: 143,
      cleanupOk: true,
    );
    await tester.runAsync(controller.pollOnce);
    await settle(tester, 2);
    expect(r.status, TransferStatus.cancelled);
    expect(conn.detachedFinalized, isNotEmpty);
    expect(find.text('Cancelled'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('an unwatched running record offers re-attach after restart', (
    tester,
  ) async {
    await buildEnv(tester, ssh: Ui2Connector());
    final controller = TransfersController(
      pollInterval: const Duration(hours: 1),
    );
    final r = TransferRecord(
      id: '2',
      srcHostId: 's',
      srcLabel: 'a',
      dstHostId: 'd',
      dstLabel: 'b',
      dstAddress: '10.0.0.2',
      paths: const ['/x', '/y'],
      destPath: '/z',
      job: const DetachedJob(tool: 'rsync', tmp: '/tmp/termiux-y', marker: 'm', pid: 7),
      startedAt: DateTime(2026),
    );
    controller.records.add(r);
    await tester.pumpWidget(
      wrap(TransfersScreen(controller: controller, hosts: const [])),
    );
    await settle(tester, 2);
    expect(find.byKey(const Key('reattach-2')), findsOneWidget);
    expect(find.textContaining('2 items'), findsOneWidget);
    // Round trip through JSON keeps the handle.
    final back = TransferRecord.fromJson(r.toJson());
    expect(back.job.pid, 7);
    expect(back.paths, ['/x', '/y']);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('a re-attached copy without a destination keeps cleanup pending', (
    tester,
  ) async {
    final env = await buildEnv(
      tester,
      ssh: Ui2Connector(),
      hosts: [_h('src-box', '10.0.0.1')],
    );
    final conn =
        await tester.runAsync(
              () => env.ssh.connect(
                const SshTarget(host: '10.0.0.1'),
                const SshCredentials(username: 'root', password: 'secret'),
                verifyHostKey: (_) => true,
              ),
            )
            as Ui2Connection;
    final controller = TransfersController(
      pollInterval: const Duration(hours: 1),
    );
    final r = TransferRecord(
      id: '3',
      srcHostId: 's',
      srcLabel: 'a',
      dstHostId: 'd',
      dstLabel: 'b',
      dstAddress: '10.0.0.2',
      paths: const ['/x'],
      destPath: '/z',
      job: const DetachedJob(tool: 'rsync', tmp: '/tmp/termiux-z', marker: 'm', pid: 9),
      startedAt: DateTime(2026),
    );
    controller.records.add(r);
    conn.detachedNext = const DetachedProgress(
      status: DetachedStatus.finished,
      exitCode: 0,
    );
    controller.watch(r, conn);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(r.status, TransferStatus.done);
    expect(conn.detachedFinalized, isNotEmpty);
    expect(r.cleanupOk, isFalse);
    controller.dispose();
  });
}

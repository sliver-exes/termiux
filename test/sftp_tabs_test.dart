import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';
import 'package:termiux/view/transfer/transfers.dart';

import 'support/ui2_support.dart';

Host _h(String id, String name, String addr) => Host(
  id: id,
  label: name,
  address: addr,
  username: 'root',
  auth: const AuthRef.password('secret'),
);

Future<(AppSession, Ui2Connection)> _sftp(Host host) async {
  final conn = Ui2Connection(
    ChmodSftp(
      files: {
        '/readme.txt': [104, 105],
        '/data/a.bin': [1, 2, 3],
      },
    ),
  );
  final s = SessionManager.instance.create(host, SessionKind.sftp);
  s.attach(conn, sftpClient: await conn.openSftp());
  return (s, conn);
}

Future<AppSession> _terminal(Host host) async {
  final conn = Ui2Connection(ChmodSftp());
  final s = SessionManager.instance.create(host, SessionKind.terminal);
  s.attach(conn, shellSession: await conn.openShell());
  return s;
}

void main() {
  testWidgets('two SFTP tabs; Transfer to… lists the other tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await buildEnv(
      tester,
      hosts: [_h('h1', 'alpha', '10.0.0.1'), _h('h2', 'beta', '10.0.0.2')],
    );
    late AppSession a;
    late AppSession b;
    late Ui2Connection ca;
    await tester.runAsync(() async {
      final ra = await _sftp(_h('h1', 'alpha', '10.0.0.1'));
      final rb = await _sftp(_h('h2', 'beta', '10.0.0.2'));
      a = ra.$1;
      ca = ra.$2;
      b = rb.$1;
    });
    final controller = TransfersController(
      pollInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(
      MaterialApp(home: SftpTabsScreen(controller: controller)),
    );
    SessionManager.instance.selectSftp(a);
    await settle(tester, 6);

    expect(find.byKey(Key('tab_${a.id}')), findsOneWidget);
    expect(find.byKey(Key('tab_${b.id}')), findsOneWidget);
    expect(SessionManager.instance.sftps, [a, b]);

    await tester.longPress(find.byKey(const Key('sftpEntry_readme.txt')));
    await settle(tester, 3);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sftpTransferTo')));
    await settle(tester, 4);

    expect(find.byKey(Key('sendTo_${b.id}')), findsOneWidget);
    expect(find.byKey(Key('sendTo_${a.id}')), findsNothing);
    expect(find.text('beta:/'), findsOneWidget);

    await tester.tap(find.byKey(Key('sendTo_${b.id}')));
    await settle(tester, 4);
    await tester.tap(find.byKey(const Key('startTransfer')));
    await settle(tester, 6);
    expect(ca.detachedStarts.single, ['/readme.txt', '->', '10.0.0.2', '/']);
    expect(controller.records.single.isRunning, isTrue);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('switch SFTP -> terminal -> SFTP keeps both sessions', (
    tester,
  ) async {
    await buildEnv(tester);
    late AppSession term;
    late AppSession sftp;
    await tester.runAsync(() async {
      term = await _terminal(_h('h1', 'alpha', 'a'));
      sftp = (await _sftp(_h('h2', 'beta', 'b'))).$1;
    });
    term.terminal.write('keepme');
    await tester.pumpWidget(launcher((c) => showSftpTabs(c, sftp)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester, 6);

    expect(find.byType(SftpTabsScreen), findsOneWidget);
    // One strip shows both kinds.
    expect(find.byKey(Key('tab_${term.id}')), findsOneWidget);
    expect(find.byKey(Key('tab_${sftp.id}')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sftpEntry_data')));
    await settle(tester, 4);
    expect(sftp.sftpPath, '/data');

    await tester.tap(find.byKey(Key('tab_${term.id}')));
    await settle(tester, 6);
    expect(find.byType(TerminalTabsScreen), findsOneWidget);
    expect(find.byType(SftpTabsScreen), findsNothing);
    expect(term.terminal.buffer.getText(), contains('keepme'));
    expect(find.byKey(Key('tab_${sftp.id}')), findsOneWidget);

    await tester.tap(find.byKey(Key('tab_${sftp.id}')));
    await settle(tester, 6);
    expect(find.byType(SftpTabsScreen), findsOneWidget);
    expect(find.byType(TerminalTabsScreen), findsNothing);
    expect(find.byKey(const Key('crumb_/data')), findsOneWidget);
    expect(term.isLive, isTrue);
    expect(sftp.isLive, isTrue);
    expect(SessionManager.instance.sessions, [term, sftp]);
  });

  testWidgets('a dropped SFTP connection shows Reconnect', (tester) async {
    await buildEnv(tester);
    late AppSession sftp;
    late Ui2Connection conn;
    await tester.runAsync(() async {
      final r = await _sftp(_h('h1', 'alpha', '10.0.0.1'));
      sftp = r.$1;
      conn = r.$2;
    });
    await tester.pumpWidget(launcher((c) => showSftpTabs(c, sftp)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester, 6);
    expect(find.text('Reconnect'), findsNothing);

    await tester.runAsync(() async {
      conn.drop();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester, 4);
    expect(sftp.status, SessionStatus.dropped);
    expect(find.text('Reconnect'), findsOneWidget);
  });
}

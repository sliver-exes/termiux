import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

class _Io implements SftpLocalIo {
  _Io(this.uploads);
  final List<String> uploads;
  @override
  Future<List<String>> pickUploads() async => uploads;
  @override
  Future<String?> downloadPath(String fileName) async => null;
}

ChmodSftp _client() => ChmodSftp(
  files: {
    '/readme.txt': [104, 105],
    '/notes.txt': [110],
    '/.secret': [1],
    '/data/a.bin': [1, 2, 3],
  },
);

Future<ChmodSftp> _show(WidgetTester tester, {SftpLocalIo? io}) async {
  final c = _client();
  await tester.pumpWidget(
    wrap(
      SftpScreen(
        title: 'web-1',
        client: c,
        initialPath: '/',
        localIo: io ?? const DefaultSftpLocalIo(),
      ),
    ),
  );
  await settle(tester, 3);
  return c;
}

void main() {
  testWidgets('navigate into a folder and back up; hidden files toggle', (
    tester,
  ) async {
    await _show(tester);
    expect(find.byKey(const Key('sftpEntry_data')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_.secret')), findsNothing);

    await tester.tap(find.byKey(const Key('sftpEntry_data')));
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_a.bin')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsNothing);

    await tester.tap(find.byKey(const Key('sftpUp')));
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpMenu')));
    await settle(tester, 5);
    await tester.tap(find.text('Show hidden files'));
    await settle(tester, 5);
    expect(find.byKey(const Key('sftpEntry_.secret')), findsOneWidget);
  });

  testWidgets('rename a file', (tester) async {
    final c = await _show(tester);
    await tester.tap(find.byKey(const Key('sftpMore_readme.txt')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('action_Rename')));
    await settle(tester, 5);
    await tester.enterText(find.byKey(const Key('sftpTextInput')), 'intro.txt');
    await tester.tap(find.byKey(const Key('sftpTextOk')));
    await settle(tester, 3);

    expect(find.byKey(const Key('sftpEntry_intro.txt')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsNothing);
    expect((await c.stat('/intro.txt')).size, 2);
  });

  testWidgets('delete asks for confirmation; cancel keeps the file', (
    tester,
  ) async {
    final c = await _show(tester);
    await tester.tap(find.byKey(const Key('sftpMore_notes.txt')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('action_Delete')));
    await settle(tester, 5);
    expect(find.text('Delete notes.txt?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('deleteCancel')));
    await settle(tester, 5);
    expect(find.byKey(const Key('sftpEntry_notes.txt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpMore_notes.txt')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('action_Delete')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('deleteConfirm')));
    await settle(tester, 3);

    expect(find.byKey(const Key('sftpEntry_notes.txt')), findsNothing);
    await expectLater(c.stat('/notes.txt'), throwsA(anything));
  });

  testWidgets('mkdir and chmod', (tester) async {
    final c = await _show(tester);
    await tester.tap(find.byKey(const Key('sftpMkdir')));
    await settle(tester, 5);
    await tester.enterText(find.byKey(const Key('sftpTextInput')), 'logs');
    await tester.tap(find.byKey(const Key('sftpTextOk')));
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_logs')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpMore_readme.txt')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('action_Permissions')));
    await settle(tester, 5);
    await tester.enterText(find.byKey(const Key('sftpTextInput')), '755');
    await tester.tap(find.byKey(const Key('sftpTextOk')));
    await settle(tester, 3);
    expect(c.chmods, [('/readme.txt', 493)]);
  });

  testWidgets(
    'upload runs through the transfer queue and shows in the listing',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('sftp_up_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final local = File('${dir.path}/up.txt')..writeAsStringSync('hello');
      final c = await _show(tester, io: _Io([local.path]));

      await tester.tap(find.byKey(const Key('sftpUpload')));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byKey(const Key('queueHeader')), findsOneWidget);
      expect((await c.stat('/up.txt')).size, 5);
      expect(find.byKey(const Key('sftpEntry_up.txt')), findsOneWidget);
    },
  );
}

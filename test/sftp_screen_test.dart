import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

class _Io implements SftpLocalIo {
  _Io(this.uploads);
  final List<String> uploads;
  @override
  Future<List<String>> pickUploads() async => uploads;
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

/// Listing with modes and dates.
class _DatedSftp extends ChmodSftp {
  _DatedSftp({super.files});

  @override
  Future<List<SftpEntry>> list(String path) async => [
    for (final e in await super.list(path))
      SftpEntry(
        name: e.name,
        isDirectory: e.isDirectory,
        size: e.size,
        modified: DateTime(2026, 11, 29, 22, 5),
        permissions: e.isDirectory ? 0x1ed : 0x1b4,
      ),
  ];
}

/// Listing of `/a` only returns once [gateA] completes.
class _GatedSftp extends ChmodSftp {
  _GatedSftp({super.files});
  final gateA = Completer<void>();

  @override
  Future<List<SftpEntry>> list(String path) async {
    if (path == '/a') await gateA.future;
    return super.list(path);
  }
}

void main() {
  testWidgets('rows show size, mode string and date like Termius', (
    tester,
  ) async {
    final c = _DatedSftp(
      files: {
        '/a.txt': [1, 2, 3, 4, 5, 6],
        '/big.bin': List<int>.filled(3145728, 1),
        '/d/x': [1],
      },
    );
    await tester.pumpWidget(
      wrap(SftpScreen(title: 'h', client: c, initialPath: '/')),
    );
    await settle(tester, 3);
    expect(find.text('6 bytes'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);
    expect(find.text('-rw-rw-r--'), findsWidgets);
    expect(find.text('drwxr-xr-x'), findsOneWidget);
    expect(find.text('11/29/26 10:05 PM'), findsWidgets);
  });

  testWidgets('toolbar does not overflow at 320 dp and text scale 2.0', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: wrap(
          SftpScreen(title: 'h', client: _client(), initialPath: '/'),
        ),
      ),
    );
    await settle(tester, 3);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('sftpUpload')), findsOneWidget);
  });

  testWidgets('search filters the folder listing', (tester) async {
    await _show(tester);
    await tester.tap(find.byKey(const Key('sftpSearch')));
    await settle(tester, 3);
    await tester.enterText(find.byKey(const Key('sftpSearchField')), 'read');
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_notes.txt')), findsNothing);
    await tester.tap(find.byKey(const Key('sftpSearchClose')));
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_notes.txt')), findsOneWidget);
  });

  testWidgets('navigate into a folder and back up; hidden files toggle', (
    tester,
  ) async {
    await _show(tester);
    expect(find.byKey(const Key('sftpEntry_data')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_.secret')), findsNothing);

    await tester.tap(find.byKey(const Key('sftpEntry_data')));
    await settle(tester, 3);
    await tester.pump(const Duration(milliseconds: 300)); // folder crossfade
    expect(find.byKey(const Key('sftpEntry_a.bin')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsNothing);

    await tester.tap(find.byKey(const Key('sftpUp')));
    await settle(tester, 3);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('sftpEntry_readme.txt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpMenu')));
    await settle(tester, 5);
    await tester.tap(find.text('Show hidden files'));
    await settle(tester, 5);
    expect(find.byKey(const Key('sftpEntry_.secret')), findsOneWidget);
  });

  testWidgets('rename a file', (tester) async {
    final c = await _show(tester);
    await tester.tap(find.byKey(const Key('sftpEntry_readme.txt')));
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
    await tester.tap(find.byKey(const Key('sftpEntry_notes.txt')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const Key('action_Delete')));
    await settle(tester, 5);
    expect(find.text('Delete notes.txt?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('deleteCancel')));
    await settle(tester, 5);
    expect(find.byKey(const Key('sftpEntry_notes.txt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpEntry_notes.txt')));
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
    await tester.tap(find.byKey(const Key('sftpMenu')));
    await settle(tester, 3);
    await tester.tap(find.text('New folder'));
    await settle(tester, 5);
    await tester.enterText(find.byKey(const Key('sftpTextInput')), 'logs');
    await tester.tap(find.byKey(const Key('sftpTextOk')));
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_logs')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sftpEntry_readme.txt')));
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

  group('upload to a name that already exists', () {
    Future<(ChmodSftp, String)> start(WidgetTester tester) async {
      final dir = Directory.systemTemp.createTempSync('sftp_clash_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final local = File('${dir.path}/readme.txt')..writeAsStringSync('new');
      final c = await _show(tester, io: _Io([local.path]));
      await tester.tap(find.byKey(const Key('sftpUpload')));
      await settle(tester, 3);
      expect(find.text('readme.txt already exists'), findsOneWidget);
      return (c, local.path);
    }

    Future<void> finish(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('Replace overwrites the file', (tester) async {
      final (c, _) = await start(tester);
      await tester.tap(find.byKey(const Key('clashReplace')));
      await finish(tester);
      expect((await c.stat('/readme.txt')).size, 3);
      expect(
        (await c.list('/')).where((e) => e.name.endsWith('.termiux-part')),
        isEmpty,
      );
    });

    testWidgets('Keep both uploads under a new name', (tester) async {
      final (c, _) = await start(tester);
      await tester.tap(find.byKey(const Key('clashKeepBoth')));
      await finish(tester);
      expect((await c.stat('/readme.txt')).size, 2);
      expect((await c.stat('/readme (1).txt')).size, 3);
    });

    testWidgets('Skip leaves the server untouched', (tester) async {
      final (c, _) = await start(tester);
      await tester.tap(find.byKey(const Key('clashSkip')));
      await finish(tester);
      expect((await c.stat('/readme.txt')).size, 2);
      expect(find.byKey(const Key('queueHeader')), findsNothing);
    });
  });

  test('uniqueName counts up before the extension', () {
    expect(uniqueName('a.txt', {'a.txt'}), 'a (1).txt');
    expect(uniqueName('a.txt', {'a.txt', 'a (1).txt'}), 'a (2).txt');
    expect(uniqueName('a.tar.gz', {'a.tar.gz'}), 'a.tar (1).gz');
    expect(uniqueName('Makefile', {'Makefile'}), 'Makefile (1)');
    expect(uniqueName('.env', {'.env'}), '.env (1)');
  });

  testWidgets('a slow listing does not overwrite a later navigation', (
    tester,
  ) async {
    final c = _GatedSftp(
      files: {
        '/a/x.txt': [1],
        '/b/y.txt': [2],
      },
    );
    await tester.pumpWidget(
      wrap(
        SftpScreen(
          title: 'web-1',
          client: c,
          initialPath: '/',
          localIo: const DefaultSftpLocalIo(),
        ),
      ),
    );
    await settle(tester, 3);
    await tester.tap(find.byKey(const Key('sftpEntry_a')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('sftpEntry_b')));
    await settle(tester, 3);
    c.gateA.complete();
    await settle(tester, 3);
    expect(find.byKey(const Key('sftpEntry_y.txt')), findsOneWidget);
    expect(find.byKey(const Key('sftpEntry_x.txt')), findsNothing);
  });

  test('readText refuses files that are not valid UTF-8', () async {
    final ops = SftpOps(
      ChmodSftp(
        files: {
          '/latin1.txt': [0x63, 0x61, 0x66, 0xe9],
          '/ok.txt': utf8.encode('caf\u00e9'),
        },
      ),
    );
    expect(await ops.readText('/ok.txt'), 'caf\u00e9');
    await expectLater(
      ops.readText('/latin1.txt'),
      throwsA(isA<SftpException>()),
    );
  });
}

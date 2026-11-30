import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/view/sftp/download_sink.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

/// Fake sink: "publishes" by reading the temp file into [published]; temp
/// files live in [tmp] and must be gone afterwards.
class FakeSink implements DownloadSink {
  FakeSink(this.tmp, {this.failCommit = false});
  final Directory tmp;
  final bool failCommit;
  final Map<String, List<int>> published = {};

  @override
  Future<DownloadTarget?> begin(String fileName) async =>
      _FakeTarget(this, p.join(tmp.path, fileName), fileName);
}

class _FakeTarget implements DownloadTarget {
  _FakeTarget(this.sink, this.localPath, this.name);
  final FakeSink sink;
  final String name;
  @override
  final String localPath;

  @override
  Future<String> commit() async {
    try {
      if (sink.failCommit) throw const FileSystemException('disk full');
      sink.published[name] = await File(localPath).readAsBytes();
      return 'Downloads/Termiux/$name';
    } finally {
      await abort();
    }
  }

  @override
  Future<void> abort() async {
    final f = File(localPath);
    if (f.existsSync()) f.deleteSync();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('dl_test_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('publishWhenDone', () {
    test('commits after the data is written, reports the location', () async {
      final sink = FakeSink(tmp);
      final t = (await sink.begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([1, 2, 3]);
      String? saved;
      final events = await publishWhenDone(
        t,
        Stream.value(const SftpProgress(3, 3, true)),
        isCancelled: () => false,
        onSaved: (l) => saved = l,
      ).toList();
      expect(events.single.done, isTrue);
      expect(saved, 'Downloads/Termiux/a.txt');
      expect(sink.published['a.txt'], [1, 2, 3]);
      expect(tmp.listSync(), isEmpty);
    });

    test('transfer error aborts, keeps nothing and is reported', () async {
      final sink = FakeSink(tmp);
      final t = (await sink.begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([1]);
      Object? err;
      await expectLater(
        publishWhenDone(
          t,
          Stream.error(const FileSystemException('boom')),
          isCancelled: () => false,
          onSaved: (_) => fail('must not publish'),
          onError: (e) => err = e,
        ).toList(),
        throwsA(isA<FileSystemException>()),
      );
      expect(err, isA<FileSystemException>());
      expect(sink.published, isEmpty);
      expect(tmp.listSync(), isEmpty);
    });

    test('commit failure is reported and leaves no temp file', () async {
      final sink = FakeSink(tmp, failCommit: true);
      final t = (await sink.begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([1]);
      Object? err;
      await expectLater(
        publishWhenDone(
          t,
          Stream.value(const SftpProgress(1, 1, true)),
          isCancelled: () => false,
          onSaved: (_) => fail('must not report success'),
          onError: (e) => err = e,
        ).toList(),
        throwsA(isA<FileSystemException>()),
      );
      expect(err, isNotNull);
      expect(sink.published, isEmpty);
      expect(tmp.listSync(), isEmpty);
    });

    test('cancel does not publish and cleans up', () async {
      final sink = FakeSink(tmp);
      final t = (await sink.begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([1]);
      await publishWhenDone(
        t,
        Stream.value(const SftpProgress(1, 1, true)),
        isCancelled: () => true,
        onSaved: (_) => fail('must not publish'),
      ).toList();
      expect(sink.published, isEmpty);
      expect(tmp.listSync(), isEmpty);
    });
  });

  group('MediaStoreDownloadSink', () {
    const channel = MethodChannel('termiux/downloads');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    MediaStoreDownloadSink sink() =>
        MediaStoreDownloadSink(tempRoot: () async => tmp);

    test('publishes through the channel, then deletes the temp file', () async {
      Map<Object?, Object?>? args;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'publish');
        args = call.arguments as Map<Object?, Object?>;
        expect(File(args!['path']! as String).existsSync(), isTrue);
        return {
          'name': 'a (1).txt',
          'uri': 'content://x/1',
          'location': 'Downloads/Termiux/a (1).txt',
        };
      });
      final t = (await sink().begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([9]);
      expect(t.localPath, startsWith(tmp.path));
      expect(await t.commit(), 'Downloads/Termiux/a (1).txt');
      expect(args!['name'], 'a.txt');
      expect(File(t.localPath).parent.existsSync(), isFalse);
    });

    test('channel failure raises an error and removes the temp file', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(
          code: 'publish_failed',
          message: 'MediaStore insert failed',
        ),
      );
      final t = (await sink().begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([9]);
      await expectLater(t.commit(), throwsA(isA<FileSystemException>()));
      expect(File(t.localPath).parent.existsSync(), isFalse);
    });

    test('abort removes the temp folder', () async {
      final t = (await sink().begin('a.txt'))!;
      File(t.localPath).writeAsBytesSync([9]);
      await t.abort();
      expect(File(t.localPath).parent.existsSync(), isFalse);
    });
  });

  group('SFTP screen download', () {
    Future<void> download(WidgetTester tester, FakeSink sink) async {
      await tester.pumpWidget(
        wrap(
          SftpScreen(
            title: 'web-1',
            client: ChmodSftp(
              files: {
                '/readme.txt': [104, 105],
              },
            ),
            initialPath: '/',
            downloadSink: sink,
          ),
        ),
      );
      await settle(tester, 3);
      await tester.tap(find.byKey(const Key('sftpEntry_readme.txt')));
      await settle(tester, 5);
      await tester.tap(find.byKey(const Key('action_Download')));
      await settle(tester, 8);
    }

    testWidgets('success shows the saved location, temp is deleted', (
      tester,
    ) async {
      final sink = FakeSink(tmp);
      await download(tester, sink);
      expect(
        find.text('Saved to Downloads/Termiux/readme.txt'),
        findsOneWidget,
      );
      expect(sink.published['readme.txt'], [104, 105]);
      expect(tmp.listSync(), isEmpty);
    });

    testWidgets('publish failure shows an error and keeps nothing', (
      tester,
    ) async {
      final sink = FakeSink(tmp, failCommit: true);
      await download(tester, sink);
      expect(find.textContaining('Download failed'), findsOneWidget);
      expect(sink.published, isEmpty);
      expect(tmp.listSync(), isEmpty);
    });
  });
}

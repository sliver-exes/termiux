import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';

const _host = Host(id: 'h', label: 'a', address: '1.1.1.1', username: 'u');

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSession output pipeline', () {
    final writes = <Uint8List>[];

    setUp(() {
      writes.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.sliverexes.termux_terminal_view/sessions'),
            (call) async {
              if (call.method == 'write') {
                writes.add(call.arguments['data'] as Uint8List);
                return true;
              }
              return null;
            },
          );
    });

    var now = DateTime(2026);

    AppSession make({required bool native}) {
      final s = AppSession(
        clock: () => now,
        id: 's',
        host: _host,
        kind: SessionKind.terminal,
        nativeOutput: native,
      );
      addTearDown(s.dispose);
      return s;
    }

    testWidgets('chunks of one frame reach the native view as one write', (
      tester,
    ) async {
      final s = make(native: true)..nativeSession = true;
      s.recordForTest(_b('ab'));
      s.recordForTest(_b('cd'));
      s.recordForTest(_b('ef'));
      expect(writes, isEmpty);
      await tester.pump(AppSession.nativeBatchDelay);
      expect(writes.length, 1);
      expect(utf8.decode(writes.single), 'abcdef');
    });

    testWidgets('a full batch is sent at once', (tester) async {
      final s = make(native: true)..nativeSession = true;
      s.recordForTest(Uint8List(AppSession.nativeBatchLimit));
      await tester.pump();
      expect(writes.length, 1);
      expect(writes.single.length, AppSession.nativeBatchLimit);
    });

    test('the xterm terminal is not fed when the native view renders', () {
      final s = make(native: true);
      s.writeLocal('hello');
      expect(s.terminal.buffer.getText(), isNot(contains('hello')));
      expect(s.previewText(), 'hello');
    });

    test('the xterm terminal is fed otherwise', () {
      final s = make(native: false);
      s.writeLocal('hello');
      expect(s.previewText(), 'hello');
    });

    test('replay starts after the first newline once history was trimmed', () {
      final s = make(native: true);
      s.recordForTest(_b('mid-escape\nkept\n'));
      expect(utf8.decode(s.replayBytes()), 'mid-escape\nkept\n');
      final big = Uint8List(AppSession.rawHistoryLimit);
      s.recordForTest(big);
      s.recordForTest(_b('x\nrest'));
      final replay = s.replayBytes();
      expect(utf8.decode(replay), 'rest');
    });

    test('the preview is rebuilt at most once a second', () {
      final s = make(native: true);
      s.writeLocal('one');
      expect(s.previewText(), 'one');
      s.writeLocal('\r\ntwo');
      expect(s.previewText(), 'one');
      now = now.add(AppSession.previewMinInterval);
      expect(s.previewText(), 'one\ntwo');
    });
  });
}

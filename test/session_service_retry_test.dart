import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/session/session_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('termiux/session_service');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a refused start is not retried by every update (30 s backoff)', () async {
    final calls = <String>[];
    var fail = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (fail) {
        fail = false;
        throw PlatformException(code: 'denied');
      }
      return null;
    });
    final bridge = SessionServiceBridge(enabled: true);

    bridge.update(1);
    await Future<void>.delayed(Duration.zero);
    bridge.update(1);
    await Future<void>.delayed(Duration.zero);
    bridge.update(1);
    await Future<void>.delayed(Duration.zero);

    // The second and third updates fall inside the 30 s backoff.
    expect(calls, ['start']);
  });

  test('serviceTimedOut starts the service again for the open sessions', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    final bridge = SessionServiceBridge(enabled: true);
    bridge.update(2);
    await Future<void>.delayed(Duration.zero);
    bridge.handleTimeout();
    await Future<void>.delayed(Duration.zero);

    expect(calls, ['start', 'start']);
  });

  test('listen delivers the cold-start notification action once', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return call.method == 'getInitialAction' ? 'disconnectAll' : null;
    });
    final bridge = SessionServiceBridge(enabled: true);
    final got = <String>[];
    bridge.onAction = got.add;
    bridge.listen();
    await Future<void>.delayed(Duration.zero);

    expect(got, ['disconnectAll']);
  });
}

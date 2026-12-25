import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late MethodChannel channel;
  late TermuxTerminalController controller;
  Object? Function(MethodCall)? reply;

  setUp(() {
    calls = [];
    reply = null;
    channel = const MethodChannel('test/termux_view_1');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply?.call(call);
        });
    controller = TermuxTerminalController();
  });

  tearDown(() {
    controller.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> native(String method, Object? args) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
  }

  test('write buffers until attached, then flushes in order', () async {
    controller.write(Uint8List.fromList([1, 2]));
    controller.write(Uint8List.fromList([3]));
    expect(calls, isEmpty);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls.map((c) => c.method), ['write', 'write']);
    expect(calls[0].arguments, Uint8List.fromList([1, 2]));
    expect(calls[1].arguments, Uint8List.fromList([3]));
  });

  test('a session id asks the native side whether it was re-attached', () async {
    final kept = TermuxTerminalController(sessionId: 'tab-1');
    addTearDown(kept.dispose);
    reply = (call) => call.method == 'sessionState' ? true : null;
    kept.attachChannel(channel);
    expect(await kept.sessionReused, isTrue);
    expect(calls.map((c) => c.method), ['sessionState']);
  });

  test('a new native session reports it was not re-attached', () async {
    final fresh = TermuxTerminalController(sessionId: 'tab-2');
    addTearDown(fresh.dispose);
    reply = (call) => call.method == 'sessionState' ? false : null;
    fresh.attachChannel(channel);
    expect(await fresh.sessionReused, isFalse);
  });

  test('without a session id nothing is asked', () async {
    controller.attachChannel(channel);
    expect(await controller.sessionReused, isFalse);
    expect(calls, isEmpty);
  });

  test('write after attach goes straight through; empty is ignored', () async {
    controller.attachChannel(channel);
    controller.write(Uint8List(0));
    controller.write(Uint8List.fromList([65]));
    await pumpEventQueue();
    expect(calls, hasLength(1));
    expect(calls.single.method, 'write');
  });

  test('native input, resize, selection and title reach the streams', () async {
    controller.attachChannel(channel);
    final input = <Uint8List>[];
    final sizes = <TermuxTerminalSize>[];
    final selection = <bool>[];
    final titles = <String?>[];
    controller.onInput.listen(input.add);
    controller.onResize.listen(sizes.add);
    controller.onSelectionChanged.listen(selection.add);
    controller.onTitleChanged.listen(titles.add);

    await native('input', Uint8List.fromList([0x6c, 0x73]));
    await native('resize', [100, 30]);
    await native('selection', true);
    await native('title', 'user@host');
    await pumpEventQueue();

    expect(input.single, Uint8List.fromList([0x6c, 0x73]));
    expect(sizes.single, const TermuxTerminalSize(100, 30));
    expect(controller.cols, 100);
    expect(controller.rows, 30);
    expect(selection, [true]);
    expect(controller.isSelecting, isTrue);
    expect(titles, ['user@host']);
  });

  test('sendKey passes the key name and modifiers', () async {
    controller.attachChannel(channel);
    reply = (_) => true;
    final ok = await controller.sendKey(
      TermuxKey.arrowUp,
      ctrl: true,
      alt: false,
    );
    expect(ok, isTrue);
    expect(calls.single.method, 'sendKey');
    expect(calls.single.arguments, {
      'key': 'arrowUp',
      'ctrl': true,
      'alt': false,
    });
  });

  test('updateConfig sends only what changed', () async {
    controller.attachChannel(channel);
    await controller.setFontSize(16);
    await controller.setTypeface('assets/fonts/UbuntuMono-Regular.ttf');
    await controller.setCursorStyle(TermuxCursorStyle.bar);
    await controller.setFontSize(16); // unchanged: no call
    expect(calls.map((c) => c.method), ['configure', 'configure', 'configure']);
    expect(calls[0].arguments, {'fontSize': 16.0});
    expect(calls[1].arguments, {
      'typeface': 'assets/fonts/UbuntuMono-Regular.ttf',
    });
    expect(calls[2].arguments, {'cursorStyle': 2});
  });

  test('colours are sent as ARGB ints', () async {
    controller.attachChannel(channel);
    final colors = TermuxTerminalColors(
      foreground: 0xFFD3D7CF,
      background: 0xFF000000,
      cursor: 0xFFD3D7CF,
      palette: List.generate(16, (i) => 0xFF000000 + i),
    );
    await controller.setColors(colors);
    final sent = (calls.single.arguments as Map)['colors'] as Map;
    expect(sent['background'], 0xFF000000);
    expect((sent['palette'] as List), hasLength(16));
  });

  test('pinch step is clamped, applied and reported', () async {
    controller.attachChannel(channel);
    final sizes = <double>[];
    controller.onFontSizeChanged.listen(sizes.add);
    await native('fontSizeStep', 14.0);
    await native('fontSizeStep', 99.0);
    await pumpEventQueue();
    expect(sizes, [14.0, 28.0]);
    expect(controller.config.fontSize, 28.0);
    expect(calls.where((c) => c.method == 'configure'), hasLength(2));
  });

  test('modifierUsed is reported', () async {
    controller.attachChannel(channel);
    final used = <TermuxModifierKey>[];
    controller.onModifierUsed.listen(used.add);
    await native('modifierUsed', 'ctrl');
    await native('modifierUsed', 'alt');
    await pumpEventQueue();
    expect(used, [TermuxModifierKey.ctrl, TermuxModifierKey.alt]);
  });

  test('remoteCopied reports the copied length', () async {
    controller.attachChannel(channel);
    final lengths = <int>[];
    controller.onRemoteCopied.listen(lengths.add);
    await native('remoteCopied', 42);
    await pumpEventQueue();
    expect(lengths, [42]);
  });

  test('the remote clipboard switch is sent only when it changes', () async {
    controller.attachChannel(channel);
    expect(const TermuxTerminalConfig().toMap()['allowOsc52'], isTrue);
    await controller.updateConfig(
      const TermuxTerminalConfig(allowRemoteClipboard: false),
    );
    await controller.updateConfig(
      const TermuxTerminalConfig(allowRemoteClipboard: false),
    );
    final configure = calls.where((c) => c.method == 'configure').toList();
    expect(configure, hasLength(1));
    expect(configure.single.arguments, {'allowOsc52': false});
  });

  test(
    'setModifiers sends the states; copySelection returns the text',
    () async {
      controller.attachChannel(channel);
      reply = (c) => c.method == 'copySelection' ? 'hello' : null;
      await controller.setModifiers(
        ctrl: TermuxModifier.once,
        alt: TermuxModifier.locked,
      );
      expect(calls.single.arguments, {'ctrl': 1, 'alt': 2});
      expect(await controller.copySelection(), 'hello');
    },
  );

  test('calls before attach and after dispose are no-ops', () async {
    expect(await controller.copySelection(), isNull);
    expect(await controller.sendKey(TermuxKey.tab), isFalse);
    controller.attachChannel(channel);
    controller.dispose();
    await controller.paste();
    expect(calls, isEmpty);
  });
}

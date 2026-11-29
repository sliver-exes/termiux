import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/view/settings/app_icon_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('termiux/app_icon');
  late List<MethodCall> calls;
  late int current;
  late bool failSet;

  setUp(() {
    calls = [];
    current = 1;
    failSet = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'get') return current;
          if (failSet) throw PlatformException(code: 'x');
          current = (call.arguments as Map)['icon'] as int;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pump(WidgetTester t) => t.pumpWidget(
    const MaterialApp(home: Scaffold(body: AppIconPicker())),
  );

  void androidTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await body(t);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  bool selected(WidgetTester t, int i) =>
      t.widget<ChoiceChip>(find.byKey(Key('appIcon_$i'))).selected;

  androidTest('shows both icons with the stored one selected', (t) async {
    current = 2;
    await pump(t);
    await t.pumpAndSettle();
    expect(find.text('App icon'), findsOneWidget);
    expect(selected(t, 1), isFalse);
    expect(selected(t, 2), isTrue);
  });

  androidTest('tapping icon 2 calls set(icon: 2)', (t) async {
    await pump(t);
    await t.pumpAndSettle();
    expect(selected(t, 1), isTrue);
    await t.tap(find.byKey(const Key('appIcon_2')));
    await t.pumpAndSettle();
    expect(calls.last.method, 'set');
    expect(calls.last.arguments, {'icon': 2});
    expect(selected(t, 2), isTrue);
  });

  androidTest('reverts selection when the native call fails', (t) async {
    failSet = true;
    await pump(t);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('appIcon_2')));
    await t.pumpAndSettle();
    expect(selected(t, 1), isTrue);
  });

  testWidgets('hidden off Android', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await pump(t);
      await t.pumpAndSettle();
      expect(find.text('App icon'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

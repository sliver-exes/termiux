import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/licenses.dart';
import 'package:termiux/core/diagnostics.dart';
import 'package:termiux/view/settings/settings_screen.dart';

import 'support/ui_harness.dart';

void main() {
  test('buildDiagnostics lists version, OS, ABI and Dart only', () {
    final t = buildDiagnostics(os: 'android 15', abi: 'androidArm64', dart: '3.9');
    expect(t, contains('$kAppName $kAppVersion'));
    expect(t, contains('OS: android 15'));
    expect(t, contains('ABI: androidArm64'));
    expect(t.split('\n'), hasLength(4));
  });

  testWidgets('TX8: Copy diagnostics puts the report on the clipboard', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final dir = Directory.systemTemp.createTempSync('termiux_tx8_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() => bootServices(dir));
    setSurface(tester, 800, 1600);
    await tester.pumpWidget(themed(const SettingsScreen()));
    await settle(tester);
    final row = find.byKey(const Key('copyDiagnostics'));
    await tester.scrollUntilVisible(row, 300);
    await tester.tap(row);
    await tester.pump();
    expect(copied, contains(kAppVersion));
    expect(find.text('Diagnostics copied'), findsOneWidget);
  });
}

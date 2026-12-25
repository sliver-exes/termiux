import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/view/settings/backup_sync_page.dart';
import 'package:termiux/view/settings/terminal_settings_section.dart';

import 'support/ui_harness.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> narrow(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: themed(child),
      ),
    );
    await tester.pump();
  }

  testWidgets('Font & colours does not overflow at 2.0 scale, 320 dp', (
    tester,
  ) async {
    await narrow(
      tester,
      const Scaffold(body: SingleChildScrollView(child: FontColoursSection())),
    );
    expect(find.byKey(const Key('terminalThemeTile')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Backup & sync uses the back label', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('termiux_layout_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await tester.runAsync(() => bootServices(tmp));
    await narrow(tester, const BackupSyncPage());
    expect(find.byKey(const Key('backLabel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

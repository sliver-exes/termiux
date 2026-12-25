import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/app/app_gate.dart';
import 'package:termiux/app/termiux_app.dart';
import 'package:termiux/core/settings/app_preferences.dart';

import 'support/ui_harness.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('termiux_theme_'));
  tearDown(() => dir.delete(recursive: true));

  testWidgets('an unrelated preference change keeps the same ThemeData', (
    tester,
  ) async {
    await tester.runAsync(() async => bootServices(dir));
    setSurface(tester, 420, 800);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TermiuxApp());
    await settle(tester);

    ThemeData theme() => Theme.of(tester.element(find.byType(AppGate)));
    final before = theme();

    final prefs = AppPreferences.instance;
    prefs.setConfirmDelete(!prefs.confirmDelete);
    await tester.pump();

    expect(identical(theme(), before), isTrue);
  });
}

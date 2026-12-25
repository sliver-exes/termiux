import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/app/app_gate.dart';
import 'package:termiux/app/termiux_app.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:termiux/ui/b_theme_extensions.dart';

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
    prefs.setKeepScreenOn(!prefs.keepScreenOn);
    await tester.pump();
    prefs.setFullscreenTerminal(!prefs.fullscreenTerminal);
    await tester.pump();
    prefs.setDisplayScale(1.2);
    await tester.pump();

    expect(identical(theme(), before), isTrue);
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(AppGate))).scale(1),
      closeTo(1.2, 0.001),
      reason: 'display size still reaches the app',
    );
  });

  testWidgets('a new accent builds a new ThemeData', (tester) async {
    await tester.runAsync(() async => bootServices(dir));
    setSurface(tester, 420, 800);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TermiuxApp());
    await settle(tester);

    ThemeData theme() => Theme.of(tester.element(find.byType(AppGate)));
    final before = theme();
    final prefs = AppPreferences.instance;
    prefs.setAccent(
      prefs.accent == AccentChoice.purple
          ? AccentChoice.cyan
          : AccentChoice.purple,
    );
    // The theme animates (a Tween returns the old value at t = 0).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(identical(theme(), before), isFalse);
    expect(
      theme().extension<BColors>()!.accent,
      isNot(before.extension<BColors>()!.accent),
    );
  });
}

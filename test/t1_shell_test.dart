import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/app/termiux_app.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/lock/app_lock_gate.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';

import 'support/ui_harness.dart';

class _Scaler extends TextScaler {
  const _Scaler();

  @override
  double scale(double fontSize) => fontSize * (fontSize > 10 ? 1.5 : 1.0);

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 1;
}

void main() {
  test('ScaledTextScaler keeps the system curve and compares by value', () {
    const a = ScaledTextScaler(_Scaler(), 1.2);
    expect(a.scale(14), closeTo(14 * 1.5 * 1.2, 1e-9));
    expect(a.scale(8), closeTo(8 * 1.2, 1e-9));
    expect(a, const ScaledTextScaler(_Scaler(), 1.2));
    expect(a.hashCode, const ScaledTextScaler(_Scaler(), 1.2).hashCode);
    expect(a, isNot(const ScaledTextScaler(_Scaler(), 1.1)));
  });

  testWidgets(
    'back is consumed while locked and leaves the app at Vaults root',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('termiux_t1_');
      addTearDown(() => dir.delete(recursive: true));
      await tester.runAsync(() async => bootServices(dir));
      setSurface(tester, 420, 800);
      var exits = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') {
            exits++;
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
      await tester.pumpWidget(const TermiuxApp());
      expect(AppLockGate.isLocked, isTrue); // covered until settings load
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, 0);
      await settle(tester);
      expect(AppLockGate.isLocked, isFalse);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, 1);
    },
  );

  testWidgets('display size slider previews live and clears on release', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    prefs.setDisplayScale(1.0);
    addTearDown(() => prefs.setDisplayScale(1.0));
    await t.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: AppearanceSettingsSection()),
        ),
      ),
    );
    final slider = find.byKey(const Key('displaySizeSlider'));
    final g = await t.startGesture(t.getCenter(slider));
    await g.moveBy(const Offset(60, 0));
    await t.pump();
    expect(prefs.previewDisplayScale.value, isNotNull);
    expect(prefs.displayScale, 1.0);
    await g.up();
    await t.pump();
    expect(prefs.previewDisplayScale.value, isNull);
    expect(prefs.displayScale, isNot(1.0));
  });

  testWidgets('back on Settings selects Vaults', (tester) async {
    final dir = Directory.systemTemp.createTempSync('termiux_t1_');
    addTearDown(() => dir.delete(recursive: true));
    await tester.runAsync(() async => bootServices(dir));
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HomeScreen()));
    await settle(tester);
    int selected() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await settle(tester);
    expect(selected(), 2);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(selected(), 0);
  });
}

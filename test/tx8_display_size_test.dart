import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';

void main() {
  testWidgets('display size slider commits the preference only on release', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    prefs.setDisplayScale(1.0);
    var notified = 0;
    void count() => notified++;
    prefs.addListener(count);
    addTearDown(() {
      prefs.removeListener(count);
      prefs.setDisplayScale(1.0);
    });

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
    final gesture = await t.startGesture(t.getCenter(slider));
    await gesture.moveBy(const Offset(60, 0));
    await t.pump();
    expect(notified, 0, reason: 'dragging must not notify the app root');
    expect(prefs.displayScale, 1.0);
    await gesture.up();
    await t.pump();
    expect(prefs.displayScale, isNot(1.0));
  });

  testWidgets('semantic increase commits the preference (slider.dart:2006)', (
    t,
  ) async {
    // Flutter 3.44 slider.dart:2006-2012: increaseAction calls onChangeStart,
    // onChanged and onChangeEnd, so a screen reader or arrow key commits
    // through onChangeEnd without a drag.
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    prefs.setDisplayScale(1.0);
    addTearDown(() => prefs.setDisplayScale(1.0));
    final handle = t.ensureSemantics();

    await t.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: AppearanceSettingsSection()),
        ),
      ),
    );
    t.semantics.performAction(
      find.semantics.byPredicate(
        (n) => n.getSemanticsData().hasAction(SemanticsAction.increase),
      ),
      SemanticsAction.increase,
    );
    await t.pump();
    expect(prefs.displayScale, greaterThan(1.0));
    handle.dispose();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

import 'support/ui2_support.dart';

void main() {
  testWidgets('TX1: extra-key taps and tab switches tick the haptic motor', (
    tester,
  ) async {
    final ticks = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          ticks.add(call.arguments as String);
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
    await buildEnv(tester);
    AppPreferences.instance.setExtraKeysBar('always');
    addTearDown(() => AppPreferences.instance.setExtraKeysBar('auto'));
    late AppSession a;
    late AppSession b;
    await tester.runAsync(() async {
      for (final h in const [
        Host(id: 'h1', label: 'alpha', address: 'a'),
        Host(id: 'h2', label: 'beta', address: 'b'),
      ]) {
        final conn = Ui2Connection(ChmodSftp());
        final s = SessionManager.instance.create(h, SessionKind.terminal);
        s.attach(conn, shellSession: await conn.openShell());
        if (h.id == 'h1') {
          a = s;
        } else {
          b = s;
        }
      }
    });
    await tester.pumpWidget(launcher((c) => showTerminalTabs(c, a)));
    await tester.tap(find.byKey(const Key('launch')));
    await settle(tester);

    ticks.clear();
    await tester.tap(find.byKey(const Key('extraKey_ESC')));
    await tester.tap(find.byKey(const Key('extraKey_|')));
    await tester.tap(find.byKey(const Key('extraKey_CTRL')));
    await settle(tester);
    expect(ticks, everyElement('HapticFeedbackType.selectionClick'));
    expect(ticks.length, 3);

    ticks.clear();
    await tester.tap(find.byKey(Key('tab_${b.id}')));
    await settle(tester);
    expect(ticks, ['HapticFeedbackType.selectionClick']);
  });
}

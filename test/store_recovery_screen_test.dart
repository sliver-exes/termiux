import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/store_recovery_screen.dart';
import 'package:termiux/core/ui/termius_theme.dart';

void main() {
  Future<StoreRecovery?> choose(WidgetTester tester, Key button) async {
    StoreRecovery? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTermiusTheme(brightness: Brightness.dark),
        home: StoreRecoveryScreen(onChoose: (c) => picked = c),
      ),
    );
    expect(find.text('Vault key missing'), findsOneWidget);
    await tester.tap(find.byKey(button));
    await tester.pump();
    return picked;
  }

  testWidgets('Restore from backup reports the restore choice', (tester) async {
    expect(
      await choose(tester, const Key('emptyAction')),
      StoreRecovery.restore,
    );
  });

  testWidgets('Start empty reports the start-empty choice', (tester) async {
    expect(
      await choose(tester, const Key('startEmpty')),
      StoreRecovery.startEmpty,
    );
  });
}

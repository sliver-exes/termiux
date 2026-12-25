import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/view/home/welcome_screen.dart';

void main() {
  testWidgets('welcome screen scrolls in landscape instead of overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeScreen(onDone: ({required bool openSync}) {}),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.byKey(const Key('getStarted')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('getStarted')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

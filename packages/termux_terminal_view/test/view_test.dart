import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';

void main() {
  testWidgets('renders nothing off Android', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final controller = TermuxTerminalController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TermuxTerminalView(controller: controller),
      ),
    );
    expect(find.byType(TermuxTerminalView), findsOneWidget);
    expect(find.byType(PlatformViewLink), findsNothing);
    expect(controller.isAttached, isFalse);
    // Must be reset before the test ends.
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('builds a platform view on Android', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final controller = TermuxTerminalController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TermuxTerminalView(controller: controller),
      ),
    );
    expect(find.byType(PlatformViewLink), findsOneWidget);
    // Must be reset before the test ends.
    debugDefaultTargetPlatformOverride = null;
  });
}

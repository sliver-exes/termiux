import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/view/terminal/settled_keyboard_inset.dart';
import 'package:termiux/view/terminal_visuals.dart';


void main() {
  setUp(SettledKeyboardInset.lastOpenInsets.clear);

  Future<List<double>> run(
    WidgetTester tester,
    List<double> frames, {
    double? cached,
    Orientation cachedFor = Orientation.landscape,
  }) async {
    SettledKeyboardInset.lastOpenInsets.clear();
    if (cached != null) SettledKeyboardInset.lastOpenInsets[cachedFor] = cached;
    final settled = <double>[];
    await tester.pumpWidget(
      Builder(
        builder: (context) => MediaQuery.fromView(
          view: View.of(context),
          child: SettledKeyboardInset(
          builder: (_, raw, s) {
            settled.add(s);
            return const SizedBox();
          },
          ),
        ),
      ),
    );
    for (final f in frames) {
      tester.view.viewInsets = FakeViewPadding(bottom: f);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    addTearDown(tester.view.resetViewInsets);
    return settled;
  }

  testWidgets('first open: one settled change after the animation', (t) async {
    t.view.devicePixelRatio = 1;
    final s = await run(t, [20, 60, 120, 200, 280, 300, 300]);
    expect(s.toSet().toList(), [0.0, 300.0]);
    expect(s.where((v) => v == 0).length, greaterThan(3));
  });

  testWidgets('later open: target taken on the first frame', (t) async {
    t.view.devicePixelRatio = 1;
    final s = await run(t, [20, 60, 120, 200, 280, 300], cached: 300);
    expect(s.skip(1).first, 300.0);
    expect(s.toSet().length, 2);
  });

  testWidgets('a height cached for the other orientation is not used', (t) async {
    t.view.devicePixelRatio = 1; // the default 800x600 view is landscape
    final s = await run(
      t,
      [20, 60, 120, 200],
      cached: 300,
      cachedFor: Orientation.portrait,
    );
    expect(s.skip(1).first, 0.0);
    expect(s.toSet().toList(), [0.0, 200.0]);
  });

  testWidgets('close: terminal takes 0 on the first falling frame', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    final s = await run(t, [250, 150, 60, 0]);
    expect(s.first, 300.0);
    expect(s.last, 0.0);
    expect(s.toSet().length, 2);
  });

  testWidgets('arrow tile repeats while held; a tap fires once', (t) async {
    var n = 0;
    Widget tile(String l) => MaterialApp(
      home: Scaffold(
        body: TerminalShortcutTile.button(label: l, onPressed: () => n++),
      ),
    );
    await t.pumpWidget(tile('↑'));
    final g = await t.startGesture(t.getCenter(find.byType(InkWell)));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 240));
    await g.up();
    await t.pump();
    expect(n, greaterThanOrEqualTo(4));
    n = 0;
    await t.tap(find.byType(InkWell));
    expect(n, 1);
    await t.pumpWidget(tile('TAB'));
    n = 0;
    final h = await t.startGesture(t.getCenter(find.byType(InkWell)));
    await t.pump(const Duration(milliseconds: 900));
    await h.up();
    await t.pump();
    expect(n, 1);
  });
}

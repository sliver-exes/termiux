import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/ui/theme.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_status_dot.dart';
import 'package:termiux/ui/widgets/b_tab_bar.dart';

Widget _host(Widget child, {double scale = 1, double width = 320}) =>
    MaterialApp(
      theme: buildAppTheme(brightness: Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 640),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('BTabBar tab hit area is 48 dp tall', (t) async {
    await t.pumpWidget(
      _host(BTabBar(labels: const ['a', 'b'], index: 0, onChanged: (_) {})),
    );
    expect(t.getSize(find.byType(InkWell).first).height, 48);
  });

  testWidgets('BTabBar scrolls the selected tab into view', (t) async {
    final labels = [for (var i = 0; i < 12; i++) 'tab number $i'];
    Widget bar(int i) =>
        _host(BTabBar(labels: labels, index: i, onChanged: (_) {}));
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(bar(0));
    await t.pumpWidget(bar(11));
    await t.pumpAndSettle();
    final r = t.getRect(find.text('tab number 11'));
    expect(r.right, lessThanOrEqualTo(320));
  });

  testWidgets('BRow survives a wide trailing at scale 2.0 and 320 dp', (
    t,
  ) async {
    await t.pumpWidget(
      _host(
        const BRow(
          title: 'a-rather-long-host-name.example.com',
          subtitle: 'ssh',
          leading: Icon(Icons.dns),
          trailing: SizedBox(width: 400, child: Text('trailing')),
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('BStatusDot exposes its label only when given', (t) async {
    await t.pumpWidget(
      _host(const BStatusDot(Colors.green, label: 'Connected')),
    );
    expect(find.bySemanticsLabel('Connected'), findsOneWidget);
  });

  testWidgets('BBackLabel.leadingWidth grows with text scale', (t) async {
    late double w1, w2;
    await t.pumpWidget(
      _host(
        Builder(
          builder: (c) {
            w1 = BBackLabel.leadingWidth(c, 'Settings');
            return const SizedBox();
          },
        ),
      ),
    );
    await t.pumpWidget(
      _host(
        Builder(
          builder: (c) {
            w2 = BBackLabel.leadingWidth(c, 'Settings');
            return const SizedBox();
          },
        ),
        scale: 2,
        width: 800,
      ),
    );
    expect(w2, greaterThan(w1));
  });
}

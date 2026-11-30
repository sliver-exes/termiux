import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:termiux/core/ui/termius_theme.dart';

void main() {
  testWidgets('one label size, 40 dp buttons, no overflow at 360 dp x1.3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTermiusTheme(brightness: Brightness.dark),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: w!,
        ),
        home: Scaffold(
          body: Column(
            children: [
              FilledButton(key: const Key('f'), onPressed: () {}, child: const Text('Filled')),
              FilledButton.tonal(key: const Key('t'), onPressed: () {}, child: const Text('Tonal')),
              OutlinedButton(key: const Key('o'), onPressed: () {}, child: const Text('Outlined')),
              TextButton(key: const Key('x'), onPressed: () {}, child: const Text('Text')),
              SegmentedButton<int>(
                key: const Key('s'),
                segments: const [
                  ButtonSegment(value: 0, label: Text('Password')),
                  ButtonSegment(value: 1, label: Text('Key')),
                  ButtonSegment(value: 2, label: Text('Identity')),
                ],
                selected: const {0},
              ),
              const Chip(key: Key('c'), label: Text('Chip')),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    double size(String label) => tester
        .widget<DefaultTextStyle>(
          find.ancestor(of: find.text(label), matching: find.byType(DefaultTextStyle)).first,
        )
        .style
        .fontSize!;
    final sizes = {for (final l in ['Filled', 'Tonal', 'Outlined', 'Text', 'Password', 'Chip']) l: size(l)};
    expect(sizes.values.toSet().length, 1, reason: '$sizes');
    expect(sizes['Filled'], 14);
    final h = [for (final k in ['f', 't', 'o', 'x']) tester.getSize(find.byKey(Key(k))).height];
    expect(h.toSet().length, 1, reason: '$h');
    expect(h.first, greaterThanOrEqualTo(40));
  });

  testWidgets('txDuration is zero with Remove animations', (tester) async {
    late Duration on;
    late Duration off;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            on = txDuration(c);
            return MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: true),
              child: Builder(
                builder: (c2) {
                  off = txDuration(c2);
                  return const SizedBox();
                },
              ),
            );
          },
        ),
      ),
    );
    expect(on, const Duration(milliseconds: 200));
    expect(off, Duration.zero);
  });
}

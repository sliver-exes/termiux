import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/ui/theme.dart';
import 'package:termiux/view/vault/choosers.dart';

void main() {
  testWidgets('chooseOne marks the current option, and None when unset', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBTheme(brightness: Brightness.dark),
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    unawaited(
      chooseOne(
        ctx,
        title: 'Pick',
        options: const [('a', 'Alpha'), ('b', 'Beta')],
        current: 'b',
      ),
    );
    await tester.pumpAndSettle();
    Matcher sel(bool v) =>
        isSemantics(hasSelectedState: true, isSelected: v);
    expect(tester.getSemantics(find.byKey(const Key('choice_b'))), sel(true));
    expect(tester.getSemantics(find.byKey(const Key('choice_a'))), sel(false));
    expect(
      tester.getSemantics(find.byKey(const Key('choiceNone'))),
      sel(false),
    );
    handle.dispose();
  });
}

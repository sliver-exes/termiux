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
    chooseOne(
      ctx,
      title: 'Pick',
      options: const [('a', 'Alpha'), ('b', 'Beta')],
      current: 'b',
    );
    await tester.pumpAndSettle();
    bool sel(Key k) => tester
        .getSemantics(find.byKey(k))
        .hasFlag(SemanticsFlag.isSelected);
    expect(sel(const Key('choice_b')), isTrue);
    expect(sel(const Key('choice_a')), isFalse);
    expect(sel(const Key('choiceNone')), isFalse);
    handle.dispose();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/ui/termius_theme.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('TX9: muted text meets 4.5:1 on the light backgrounds', () {
    expect(_ratio(Tx.lightGrey1, Tx.lightGrey7), greaterThanOrEqualTo(4.5));
    expect(_ratio(Tx.lightGrey1, Colors.white), greaterThanOrEqualTo(4.5));
  });

  test('TX9: muted text stays within 48 per channel of the Termius value', () {
    const termius = Color(0xff798c94);
    for (final d in [
      (Tx.lightGrey1.r - termius.r),
      (Tx.lightGrey1.g - termius.g),
      (Tx.lightGrey1.b - termius.b),
    ]) {
      expect((d * 255).abs(), lessThanOrEqualTo(48));
    }
  });
}

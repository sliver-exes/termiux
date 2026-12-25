import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/ui/tokens.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('TX9: muted text meets 4.5:1 on the light backgrounds', () {
    const p = BPalette.light;
    for (final bg in [p.bg, p.surf, p.surf2]) {
      expect(_ratio(p.fg2, bg), greaterThanOrEqualTo(4.5));
      expect(_ratio(p.fg3Text, bg), greaterThanOrEqualTo(4.5));
    }
  });

  test('TX9: muted text meets 4.5:1 on the dark backgrounds', () {
    const p = BPalette.dark;
    for (final bg in [p.bg, p.surf, p.surf2]) {
      expect(_ratio(p.fg2, bg), greaterThanOrEqualTo(4.5));
      expect(_ratio(p.fg3Text, bg), greaterThanOrEqualTo(4.5));
    }
  });
}

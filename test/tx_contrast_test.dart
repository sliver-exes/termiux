import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/ui/accent_choice.dart';
import 'package:termiux/ui/b_theme_extensions.dart';

double _ratio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final accent in AccentChoice.values) {
    for (final dark in [false, true]) {
      final c = BColors.of(
        dark ? Brightness.dark : Brightness.light,
        accent.color,
      );
      final name = '${accent.name} ${dark ? 'dark' : 'light'}';
      group('AA contrast $name', () {
        test('text and muted on every surface', () {
          for (final bg in [c.bg, c.surf, c.surf2]) {
            expect(_ratio(c.fg, bg), greaterThanOrEqualTo(4.5));
            expect(_ratio(c.fg2, bg), greaterThanOrEqualTo(4.5));
            expect(_ratio(c.fg3Text, bg), greaterThanOrEqualTo(4.5));
          }
        });
        test('hint is at least 3:1 on cards', () {
          expect(_ratio(c.fg3, c.surf), greaterThanOrEqualTo(3.0));
        });
        test('status colours on card', () {
          for (final s in [c.p.ok, c.p.warn, c.p.bad]) {
            expect(_ratio(s, c.surf), greaterThanOrEqualTo(4.5));
          }
        });
        test('accent text and fill', () {
          expect(_ratio(c.accentText, c.bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(c.accentText, c.surf2), greaterThanOrEqualTo(4.5));
          expect(_ratio(c.accentInk, c.accentFill), greaterThanOrEqualTo(4.5));
        });
      });
    }
  }
}

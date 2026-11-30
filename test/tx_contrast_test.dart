import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/core/ui/termius_theme.dart';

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
      final c = dark ? TxColors.dark(accent.color) : TxColors.light(accent.color);
      final name = '${accent.name} ${dark ? 'dark' : 'light'}';
      group('AA contrast $name', () {
        test('text and muted on every surface', () {
          for (final bg in [c.bg, c.card, c.chip, c.surfaceVariant]) {
            expect(_ratio(c.text, bg), greaterThanOrEqualTo(4.5));
            expect(_ratio(c.muted, bg), greaterThanOrEqualTo(4.5));
          }
        });
        test('hint is at least 3:1 on cards', () {
          expect(_ratio(c.hint, c.card), greaterThanOrEqualTo(3.0));
        });
        test('status colours on card', () {
          for (final s in [c.success, c.warn, c.danger]) {
            expect(_ratio(s, c.card), greaterThanOrEqualTo(4.5));
          }
        });
        test('accent text and fill', () {
          expect(_ratio(c.accentText, c.bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(c.accentText, c.chip), greaterThanOrEqualTo(4.5));
          expect(_ratio(c.onAccent, c.accentStrong), greaterThanOrEqualTo(4.5));
        });
        test('tile and fab foregrounds', () {
          expect(_ratio(c.tileFg, c.tile), greaterThanOrEqualTo(4.5));
          expect(_ratio(c.fabFg, c.fab), greaterThanOrEqualTo(4.5));
        });
      });
    }
  }
}

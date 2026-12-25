import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/theme.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/transitions.dart';

double _ratio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('B tokens', () {
    test('dark palette matches the plan table', () {
      expect(BPalette.dark.bg, const Color(0xff0a0a0b));
      expect(BPalette.dark.surf, const Color(0xff111113));
      expect(BPalette.dark.surf2, const Color(0xff1a1a1d));
      expect(BPalette.dark.line, const Color(0xff232327));
      expect(AppAccent.color, const Color(0xff3ddc97));
    });

    for (final p in [BPalette.dark, BPalette.light]) {
      final name = p == BPalette.dark ? 'dark' : 'light';
      test('$name: small text colours reach 4.5:1 on bg, surf, surf2', () {
        for (final bg in [p.bg, p.surf, p.surf2]) {
          expect(_ratio(p.fg, bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(p.fg2, bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(p.fg3Text, bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(p.ok, bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(p.warn, bg), greaterThanOrEqualTo(4.5));
          expect(_ratio(p.bad, bg), greaterThanOrEqualTo(4.5));
        }
      });
      test('$name: hint colour reaches 3:1 on bg and surf', () {
        expect(_ratio(p.fg3, p.bg), greaterThanOrEqualTo(3));
        expect(_ratio(p.fg3, p.surf), greaterThanOrEqualTo(3));
      });
    }
  });

  group('buildBTheme', () {
    test('has no elevation, no tint and a flat primary button', () {
      final t = buildBTheme(brightness: Brightness.dark);
      expect(t.cardTheme.elevation, 0);
      expect(t.colorScheme.surfaceTint, Colors.transparent);
      expect(t.scaffoldBackgroundColor, BPalette.dark.bg);
      expect(t.dividerTheme.color, BPalette.dark.line);
      expect(t.extension<BColors>(), isNotNull);
      expect(t.extension<StatusColors>()!.ok, BPalette.dark.ok);
      expect(t.extension<ChartColors>()!.series1, AppAccent.chart1);
    });

    test('Android keeps predictive back, other platforms use B', () {
      final t = buildBTheme(brightness: Brightness.dark);
      expect(
        t.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<PredictiveBackPageTransitionsBuilder>(),
      );
      expect(
        t.pageTransitionsTheme.builders[TargetPlatform.iOS],
        isA<BPageTransitionsBuilder>(),
      );
    });

    test('BThemeCache returns the identical ThemeData per key', () {
      final cache = BThemeCache();
      final a = cache.of(Brightness.dark, AppAccent.color);
      expect(identical(cache.of(Brightness.dark, AppAccent.color), a), isTrue);
      expect(
        identical(cache.of(Brightness.light, AppAccent.color), a),
        isFalse,
      );
      expect(
        identical(cache.of(Brightness.dark, const Color(0xff2091f6)), a),
        isFalse,
      );
    });

    for (final brightness in Brightness.values) {
      test('${brightness.name}: accent text and fill reach 4.5:1', () {
        for (final accent in [
          AppAccent.color,
          const Color(0xff2091f6),
          const Color(0xffdc143c),
          const Color(0xff22d3ee),
          const Color(0xff9b6bff),
        ]) {
          final b = BColors.of(brightness, accent);
          for (final bg in [b.bg, b.surf, b.surf2]) {
            expect(_ratio(b.accentText, bg), greaterThanOrEqualTo(4.5));
          }
          expect(_ratio(b.accentInk, b.accentFill), greaterThanOrEqualTo(4.5));
        }
      });
    }
  });

  group('transitions', () {
    testWidgets('page push fades in and finishes at full opacity', (
      tester,
    ) async {
      final theme = buildBTheme(
        brightness: Brightness.dark,
      ).copyWith(platform: TargetPlatform.linux);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          navigatorKey: nav,
          home: const Scaffold(body: Text('first')),
        ),
      );
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('second')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final mid = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('second'),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((f) => f.opacity.value)
          .reduce((a, b) => a < b ? a : b);
      expect(mid, inInclusiveRange(0.2, 0.99));
      await tester.pumpAndSettle();
      expect(find.text('second'), findsOneWidget);
    });

    testWidgets('motionDuration is zero with Remove animations', (
      tester,
    ) async {
      late Duration on;
      late Duration off;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              on = motionDuration(c);
              return MediaQuery(
                data: MediaQuery.of(c).copyWith(disableAnimations: true),
                child: Builder(
                  builder: (c2) {
                    off = motionDuration(c2);
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      expect(on, AppMotion.enter);
      expect(off, Duration.zero);
    });
  });
}

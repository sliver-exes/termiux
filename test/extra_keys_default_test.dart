import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('extra keys bar default', () {
    test('fresh install is Always', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await AppSettingsRepository.instance.getExtraKeysBar(), 'always');
      expect(AppPreferences.instance.extraKeysBar, 'always');
    });

    test('migration moves Auto to Always once; later Auto sticks', () async {
      SharedPreferences.setMockInitialValues({
        'terminal_extra_keys_bar': 'auto',
      });
      final repo = AppSettingsRepository.instance;
      expect(await repo.getExtraKeysBar(), 'always');
      await repo.setExtraKeysBar('auto');
      expect(await repo.getExtraKeysBar(), 'auto');
    });

    test('explicit Never and Always are kept', () async {
      SharedPreferences.setMockInitialValues({
        'terminal_extra_keys_bar': 'never',
      });
      expect(await AppSettingsRepository.instance.getExtraKeysBar(), 'never');
    });
  });

  group('motion', () {
    testWidgets('durations are zero when animations are removed', (t) async {
      late Duration d;
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (c) {
              d = txDuration(c, 150);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(d, Duration.zero);
    });

    testWidgets('durations apply otherwise', (t) async {
      late Duration d;
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (c) {
              d = txDuration(c, 150);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(d, const Duration(milliseconds: 150));
    });

    test('Android uses the system predictive-back page transition', () {
      final theme = buildTermiusTheme(brightness: Brightness.dark);
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<PredictiveBackPageTransitionsBuilder>(),
      );
    });
  });
}

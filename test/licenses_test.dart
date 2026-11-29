import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/licenses.dart';
import 'package:termiux/view/settings/settings_screen.dart';

import 'support/ui_harness.dart';

void main() {
  test('kAppVersion matches pubspec and every licence asset exists', () {
    final pub = File('pubspec.yaml').readAsStringSync();
    final v = RegExp(
      r'^version:\s*([\d.]+)',
      multiLine: true,
    ).firstMatch(pub)!.group(1);
    expect(kAppVersion, v);
    expect(pub, contains('assets/licenses/'));
    for (final (_, path) in kBundledLicenses) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('bundled licences are registered', () async {
    registerBundledLicenses((p) async => File(p).readAsStringSync());
    final names = <String>{};
    await for (final e in LicenseRegistry.licenses) {
      names.addAll(e.packages);
    }
    expect(names, containsAll(['rclone', 'Inter', 'PVE Manager']));
  });

  testWidgets('licence page opens from settings', (tester) async {
    final dir = Directory.systemTemp.createTempSync('termiux_lic_');
    addTearDown(() => dir.deleteSync(recursive: true));
    await tester.runAsync(() => bootServices(dir));
    setSurface(tester, 800, 1600);
    await tester.pumpWidget(themed(const SettingsScreen()));
    await settle(tester);
    final tile = find.byKey(const Key('aboutLicences'));
    await tester.scrollUntilVisible(tile, 300);
    await tester.tap(tile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text(kAppName), findsWidgets);
    expect(find.textContaining(kAppVersion), findsWidgets);
  });
}

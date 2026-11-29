import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/testing/fakes.dart';

/// Builds [Services] over a temp store and installs them. Call inside
/// `tester.runAsync`.
Future<Services> bootServices(Directory dir) async {
  SharedPreferences.setMockInitialValues({'termiux.onboarded': true});
  final store = RecordStore(
    file: File('${dir.path}/s'),
    secrets: MemorySecretStore(),
  );
  await store.open();
  final services = Services(
    store: store,
    rclone: RcloneRunner(
      configPath: '${dir.path}/r.conf',
      locator: () async => null,
    ),
    ssh: FakeSshConnector(),
  );
  Services.forTest(services);
  return services;
}

Widget themed(Widget home) => MaterialApp(
  theme: buildTermiusTheme(brightness: Brightness.light),
  home: home,
);

/// Lets real async work (store writes) finish, then pumps.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void setSurface(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

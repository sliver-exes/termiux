import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/view/vault/hosts_page.dart';

import 'support/ui_harness.dart';

void main() {
  late Directory dir;
  late Services services;
  setUp(() => dir = Directory.systemTemp.createTempSync('termiux_tx11_'));
  tearDown(() => dir.delete(recursive: true));

  testWidgets('TX11: tag chips filter the Hosts list in one tap', (
    tester,
  ) async {
    await tester.runAsync(() async => services = await bootServices(dir));
    await tester.runAsync(() async {
      await services.hosts.save(
        const Host(label: 'alpha', address: 'a', tags: ['prod', 'db']),
      );
      await services.hosts.save(
        const Host(label: 'beta', address: 'b', tags: ['dev']),
      );
      await services.hosts.save(const Host(label: 'gamma', address: 'g'));
    });
    setSurface(tester, 420, 800);
    await tester.pumpWidget(themed(const HostsPage()));
    await settle(tester);

    for (final t in ['db', 'dev', 'prod']) {
      expect(find.byKey(Key('tagChip_$t')), findsOneWidget);
    }
    expect(find.text('gamma'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tagChip_prod')));
    await tester.pump();
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsNothing);
    expect(find.text('gamma'), findsNothing);

    await tester.tap(find.byKey(const Key('tagChip_prod')));
    await tester.pump();
    expect(find.text('beta'), findsOneWidget);
    expect(find.text('gamma'), findsOneWidget);
  });
}

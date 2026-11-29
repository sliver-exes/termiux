import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/app/termiux_app.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/data/store/secret_store.dart';
import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/testing/fakes.dart';

void main() {
  testWidgets('shell: tabs, host list with search, group header', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('termiux_shell_');
    addTearDown(() => dir.deleteSync(recursive: true));
    late Services services;
    await tester.runAsync(() async {
      final store = RecordStore(
        file: File('${dir.path}/s'),
        secrets: MemorySecretStore(),
      );
      await store.open();
      services = Services(
        store: store,
        rclone: RcloneRunner(
          configPath: '${dir.path}/r.conf',
          locator: () async => null,
        ),
        ssh: FakeSshConnector(),
      );
      final g = await services.groups.save(const HostGroup(name: 'Servers'));
      await services.hosts.save(
        Host(label: 'web-1', address: '10.0.0.1', groupId: g.id),
      );
      await services.hosts.save(const Host(label: 'db-1', address: '10.0.0.2'));
    });
    Services.forTest(services);

    await tester.pumpWidget(const TermiuxApp());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('web-1'), findsOneWidget);
    expect(find.text('db-1'), findsOneWidget);
    expect(find.text('Servers'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'db');
    await tester.pump();
    expect(find.text('web-1'), findsNothing);
    expect(find.text('db-1'), findsOneWidget);

    for (final tab in ['SFTP', 'Keychain', 'Snippets', 'Settings', 'Hosts']) {
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(tab),
      ));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('web-1'), findsNothing); // back on Hosts, filter kept
    expect(find.text('db-1'), findsOneWidget);
  });
}

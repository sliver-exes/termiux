import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/duplicate_host.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/view/vault/host_editor.dart';

import 'support/ui_harness.dart';

void main() {
  test('findDuplicateHost matches user, address (any case) and port', () {
    const a = Host(id: '1', label: 'a', address: 'Box.Lan', username: 'root');
    expect(
      findDuplicateHost([a], address: 'box.lan', port: 22, username: 'root'),
      a,
    );
    expect(
      findDuplicateHost([a], address: 'box.lan', port: 2222, username: 'root'),
      isNull,
    );
    expect(
      findDuplicateHost([a], address: 'box.lan', port: 22, username: 'me'),
      isNull,
    );
    expect(
      findDuplicateHost(
        [a],
        address: 'box.lan',
        port: 22,
        username: 'root',
        exceptId: '1',
      ),
      isNull,
    );
  });

  late Directory dir;
  late Services services;
  setUp(() => dir = Directory.systemTemp.createTempSync('termiux_tx4_'));
  tearDown(() => dir.delete(recursive: true));

  testWidgets('TX4: editor asks before saving a second user@host:port', (
    tester,
  ) async {
    await tester.runAsync(() async => services = await bootServices(dir));
    await tester.runAsync(() async {
      await services.hosts.save(
        const Host(label: 'web', address: '10.1.1.1', username: 'root'),
      );
    });
    setSurface(tester, 420, 900);
    await tester.pumpWidget(themed(const HostEditor()));
    await tester.enterText(find.byKey(const Key('hostAddress')), '10.1.1.1');
    await tester.enterText(find.byKey(const Key('hostUsername')), 'root');
    await tester.enterText(find.byKey(const Key('hostPassword')), 'pw');
    await tester.tap(find.byKey(const Key('saveHost')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('duplicateHost')), findsOneWidget);
    expect(services.hosts.list(), hasLength(1));

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('duplicateSaveAnyway')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(services.hosts.list(), hasLength(2));
  });
}

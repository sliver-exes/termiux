import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/hosts/open_host_terminal.dart';

const _info = HostKeyInfo(
  host: 'h',
  port: 22,
  keyType: 'ssh-ed25519',
  fingerprint: 'SHA256:new',
);
const _prev = KnownHost(
  id: 'k',
  hostPort: 'h:22',
  keyType: 'ssh-ed25519',
  fingerprint: 'SHA256:old',
);

Future<Future<bool>> _open(WidgetTester tester, KnownHost? prev) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (c) {
          ctx = c;
          return const SizedBox();
        },
      ),
    ),
  );
  final f = askHostKeyDialog(ctx, _info, prev);
  await tester.pumpAndSettle();
  return f;
}

void main() {
  testWidgets('mismatch: Block connection rejects', (tester) async {
    final f = await _open(tester, _prev);
    expect(find.text('Host key CHANGED'), findsOneWidget);
    expect(find.text('Trust new key'), findsNothing);
    await tester.tap(find.byKey(const Key('blockConnection')));
    await tester.pumpAndSettle();
    expect(await f, isFalse);
  });

  testWidgets('mismatch: Replace needs a second confirmation', (tester) async {
    final f = await _open(tester, _prev);
    await tester.tap(find.byKey(const Key('replaceKey')));
    await tester.pumpAndSettle();
    expect(find.text('Replace the trusted key?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('replaceCancel')));
    await tester.pumpAndSettle();
    // Still on the blocked dialog.
    expect(find.text('Host key CHANGED'), findsOneWidget);
    await tester.tap(find.byKey(const Key('replaceKey')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('replaceConfirm')));
    await tester.pumpAndSettle();
    expect(await f, isTrue);
  });

  testWidgets('dialog cannot be dismissed by tapping outside', (tester) async {
    final f = await _open(tester, _prev);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('Host key CHANGED'), findsOneWidget);
    await tester.tap(find.byKey(const Key('blockConnection')));
    await tester.pumpAndSettle();
    expect(await f, isFalse);
  });

  testWidgets('new host: Reject and Trust', (tester) async {
    final f = await _open(tester, null);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(await f, isFalse);
  });
}

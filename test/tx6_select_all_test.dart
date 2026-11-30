import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

void main() {
  testWidgets('TX6: Select all and Invert selection in the folder menu', (
    tester,
  ) async {
    final c = ChmodSftp(
      files: {
        '/a.txt': [1],
        '/b.txt': [2],
        '/c.txt': [3],
      },
    );
    await tester.pumpWidget(
      wrap(SftpScreen(title: 'h', client: c, initialPath: '/')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sftpMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sftpSelectAll')));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);

    // Deselect one, then invert: only that one stays selected.
    await tester.tap(find.byKey(const Key('sftpEntry_a.txt')));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sftpMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sftpInvertSelection')));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
  });
}

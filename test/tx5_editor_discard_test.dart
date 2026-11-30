import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

void main() {
  testWidgets('TX5: leaving the text editor with edits asks first', (
    tester,
  ) async {
    final c = ChmodSftp(files: {'/a.txt': [104, 105]});
    await tester.pumpWidget(
      wrap(SftpScreen(title: 'h', client: c, initialPath: '/')),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('sftpEntry_a.txt')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editorSave')), findsOneWidget);

    // Untouched: back leaves straight away.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editorSave')), findsNothing);

    await tester.longPress(find.byKey(const Key('sftpEntry_a.txt')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hi there');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editorDiscard')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editorSave')), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editorDiscardYes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editorSave')), findsNothing);
  });
}

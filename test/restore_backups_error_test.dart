import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/view/settings/restore_backups_screen.dart';

class _FailingBackups implements BackupService {
  int calls = 0;

  @override
  Future<List<BackupInfo>> list() async {
    calls++;
    throw StateError('remote unreachable');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('a failing listing shows an error with Retry, not a spinner', (
    tester,
  ) async {
    final svc = _FailingBackups();
    await tester.pumpWidget(
      MaterialApp(home: RestoreBackupsScreen(service: svc)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('backupsError')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(svc.calls, 2);
  });
}

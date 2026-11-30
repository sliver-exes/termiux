import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/view/session/session_kind_icon.dart';
import 'package:termiux/view/session/session_top_bar.dart';
import 'package:termiux/view/terminal/host_picker_sheet.dart';

void main() {
  test('kind icons', () {
    expect(sessionKindIcon(SessionKind.terminal), Icons.terminal_rounded);
    expect(sessionKindIcon(SessionKind.sftp), Icons.folder_rounded);
  });

  testWidgets('tab chips show a terminal or folder icon per kind', (
    tester,
  ) async {
    const h = Host(id: 'h', label: 'alpha', address: 'a');
    final t = AppSession(id: 't1', host: h, kind: SessionKind.terminal);
    final f = AppSession(id: 'f1', host: h, kind: SessionKind.sftp);
    addTearDown(t.dispose);
    addTearDown(f.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionTopBar(
            sessions: [t, f],
            selected: t,
            onSelect: (_) {},
            onClose: (_) {},
            onAdd: () {},
          ),
        ),
      ),
    );
    Icon iconIn(String id) => tester.widget<Icon>(
      find.descendant(
        of: find.byKey(Key('tab_$id')),
        matching: find.byType(Icon),
      ).first,
    );
    expect(iconIn('t1').icon, Icons.terminal_rounded);
    expect(iconIn('t1').size, 14);
    expect(iconIn('f1').icon, Icons.folder_rounded);
    expect(iconIn('f1').size, 14);
  });

  testWidgets('host picker leading icon follows the kind', (tester) async {
    const h = Host(id: 'h', label: 'alpha', address: 'a');
    for (final (k, icon) in [
      (SessionKind.terminal, Icons.terminal_rounded),
      (SessionKind.sftp, Icons.folder_rounded),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HostPickerSheet(hosts: const [h], kind: k)),
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('tabHost_h')),
          matching: find.byIcon(icon),
        ),
        findsOneWidget,
      );
    }
  });
}

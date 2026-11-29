import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/terminal/terminal_screen.dart';
import 'package:termiux/testing/fakes.dart';

Widget app(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows output, sends bar keys, shows the two-row bar', (
    tester,
  ) async {
    late FakeTerminalSession session;
    await tester.pumpWidget(
      app(
        TerminalScreen(
          title: 'box',
          open: (cols, rows) async {
            session = FakeTerminalSession()..resizes.add((cols, rows));
            return session;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    session.sendGreeting();
    await tester.pump();

    expect(find.text('box'), findsOneWidget);
    for (final k in [
      'ESC',
      '/',
      '|',
      'HOME',
      'END',
      'PGUP',
      'TAB',
      'CTRL',
      'ALT',
      'PGDN',
    ]) {
      expect(find.byKey(Key('extraKey_$k')), findsOneWidget, reason: k);
    }

    expect(find.text('FN'), findsOneWidget);
    await tester.tap(find.byKey(const Key('extraKey_ESC')));
    await tester.tap(find.byKey(const Key('extraKey_|')));
    await tester.pump();
    expect(session.writtenText, '\x1b|');

    // Ctrl is sticky for the next bar key: Ctrl + "/" -> "/" has no control
    // mapping, so it is sent as is, and the modifier is consumed.
    await tester.tap(find.byKey(const Key('extraKey_CTRL')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('extraKey_/')));
    await tester.pump();
    expect(session.writtenText.endsWith('/'), isTrue);

    // Dispose the tree so the session is closed.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(session.closed, isTrue);
  });

  testWidgets('open failure shows the error and a reconnect button', (
    tester,
  ) async {
    var tries = 0;
    await tester.pumpWidget(
      app(
        TerminalScreen(
          title: 'box',
          open: (cols, rows) async {
            tries++;
            throw Exception('boom');
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('boom'), findsOneWidget);
    await tester.tap(find.byTooltip('Reconnect'));
    await tester.pump();
    await tester.pump();
    expect(tries, 2);
    // keep analyzer happy about the unused import
    expect(Uint8List(0), isEmpty);
  });
}

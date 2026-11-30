import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/core/ui/glass_page_transitions.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';

import 'support/ui2_support.dart';

/// Listing that can be held back to observe the screen while it loads.
class _Slow extends ChmodSftp {
  _Slow({super.files});
  Completer<void>? gate;

  @override
  Future<List<SftpEntry>> list(String path) async {
    await gate?.future;
    return super.list(path);
  }
}

void main() {
  testWidgets('animation durations are zero when animations are disabled', (
    tester,
  ) async {
    late Duration on;
    late Duration off;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            on = txDuration(c, 200);
            return MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: true),
              child: Builder(
                builder: (c2) {
                  off = txDuration(c2, 200);
                  return const SizedBox();
                },
              ),
            );
          },
        ),
      ),
    );
    expect(on, const Duration(milliseconds: 200));
    expect(off, Duration.zero);
  });

  testWidgets('SFTP folder reload keeps the rows (no spinner flicker)', (
    tester,
  ) async {
    final c = _Slow(files: {'/readme.txt': [1], '/notes.txt': [2]});
    await tester.pumpWidget(
      wrap(
        SftpScreen(title: 'web-1', client: c, initialPath: '/'),
      ),
    );
    await settle(tester, 3);
    expect(find.text('readme.txt'), findsOneWidget);

    c.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('sftpMenu')));
    await settle(tester);
    await tester.tap(find.text('Refresh'));
    await tester.pump(const Duration(milliseconds: 50));
    // Reload in flight: the old rows stay, no spinner replaces them.
    expect(find.text('readme.txt'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    c.gate!.complete();
    await settle(tester, 3);
    expect(find.text('readme.txt'), findsOneWidget);
  });
}

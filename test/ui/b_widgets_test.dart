import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/ui/theme.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_chip.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_input.dart';
import 'package:termiux/ui/widgets/b_kbd.dart';
import 'package:termiux/ui/widgets/b_nav_bar.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/ui/widgets/b_status_dot.dart';
import 'package:termiux/ui/widgets/b_tab_bar.dart';
import 'package:termiux/ui/widgets/b_toast.dart';

final _theme = buildBTheme(brightness: Brightness.dark);

Future<void> _pump(
  WidgetTester tester,
  Widget body, {
  double textScale = 1,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme,
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: body)),
    ),
  );
}

void main() {
  group('BRow', () {
    testWidgets('renders, has a 48 dp hit area and no overflow at 2.0x', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        BRow(
          key: const Key('r'),
          title: 'a-very-long-host-name.example.internal.example.com',
          subtitle: 'root@10.0.0.1:22',
          mono: true,
          leading: const Icon(Icons.dns),
          trailing: const BStatusDot(Colors.green),
          onTap: () => taps++,
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const Key('r'))).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.byKey(const Key('r')));
      expect(taps, 1);
    });

    testWidgets('a short row is at least 48 dp tall', (tester) async {
      await _pump(tester, const BRow(key: Key('r'), title: 'x'));
      expect(
        tester.getSize(find.byKey(const Key('r'))).height,
        greaterThanOrEqualTo(48),
      );
    });
  });

  testWidgets('BSectionHeader and BPanel render at 2.0x without overflow', (
    tester,
  ) async {
    await _pump(
      tester,
      const Column(
        children: [
          BSectionHeader('A SECTION WITH A LONG TITLE THAT NEEDS TO ELLIPSISE'),
          BPanel(padding: EdgeInsets.all(12), child: Text('inside the panel')),
          BPanel(tint: Colors.amber, child: Text('banner')),
        ],
      ),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('inside the panel'), findsOneWidget);
  });

  testWidgets('BChip and BKbd: 48 dp hit when tappable, const-able', (
    tester,
  ) async {
    var taps = 0;
    await _pump(
      tester,
      Row(
        children: [
          BChip('web', key: const Key('c'), onTap: () => taps++),
          const BChip('prod', accent: true),
          const BChip('on', selected: true),
          const BKbd('Ctrl'),
        ],
      ),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const Key('c'))).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.byKey(const Key('c')));
    expect(taps, 1);
  });

  testWidgets('BStatusDot is 6 px, with glow a 14 px box', (tester) async {
    await _pump(
      tester,
      const Column(
        children: [
          BStatusDot(Colors.green, key: Key('d')),
          BStatusDot(Colors.green, key: Key('g'), glow: true),
        ],
      ),
    );
    expect(tester.getSize(find.byKey(const Key('d'))), const Size(6, 6));
    expect(tester.getSize(find.byKey(const Key('g'))), const Size(14, 14));
  });

  testWidgets(
    'BButton: 38 dp painted minimum, 48 dp hit, no overflow at 2.0x',
    (tester) async {
      var taps = 0;
      await _pump(
        tester,
        Column(
          children: [
            BButton(
              key: const Key('p'),
              label: 'Connect',
              onPressed: () => taps++,
            ),
            BButton(
              key: const Key('s'),
              label: 'Cancel',
              primary: false,
              icon: Icons.close,
              onPressed: () {},
            ),
            BButton(label: 'Wide', onPressed: () {}, expand: true),
          ],
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const Key('p'))).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.byKey(const Key('p')));
      expect(taps, 1);
    },
  );

  testWidgets('BTabBar: 48 dp hit strip, selects on tap', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (c, set) => BTabBar(
              labels: const ['web-1', 'db-1', 'a-long-tab-label-here'],
              index: index,
              onChanged: (i) => set(() => index = i),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(BTabBar)).height, AppSize.hit);
    await tester.tap(find.text('db-1'));
    await tester.pump();
    expect(index, 1);
  });

  testWidgets('BNavBar: selects and moves the marker', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          bottomNavigationBar: StatefulBuilder(
            builder: (c, set) => BNavBar(
              selectedIndex: index,
              onSelected: (i) => set(() => index = i),
              items: const [
                BNavItem(icon: Icon(Icons.dns), label: 'Hosts'),
                BNavItem(icon: Icon(Icons.terminal), label: 'Terminal'),
                BNavItem(icon: Icon(Icons.folder), label: 'Files'),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Hosts'), findsOneWidget);
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(index, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BProgress scales its fill, listenable updates only the bar', (
    tester,
  ) async {
    final v = ValueNotifier<double>(0.25);
    await _pump(tester, BProgress(listenable: v));
    Transform fill() => tester.widget<Transform>(
      find.descendant(
        of: find.byType(BProgress),
        matching: find.byType(Transform),
      ),
    );
    expect(fill().transform.storage[0], closeTo(0.25, 1e-9));
    v.value = 0.75;
    await tester.pump();
    expect(fill().transform.storage[0], closeTo(0.75, 1e-9));
    v.value = 3;
    await tester.pump();
    expect(fill().transform.storage[0], 1);
  });

  testWidgets('BProgress.indeterminate sweeps on one clock and stops with it', (
    tester,
  ) async {
    await _pump(
      tester,
      const Column(
        children: [
          BProgress.indeterminate(key: Key('a')),
          BProgress.indeterminate(key: Key('b')),
        ],
      ),
    );
    double x(String k) => tester
        .widget<FractionalTranslation>(
          find.descendant(
            of: find.byKey(Key(k)),
            matching: find.byType(FractionalTranslation),
          ),
        )
        .translation
        .dx;
    expect(
      find.descendant(
        of: find.byKey(const Key('a')),
        matching: find.byType(ClipRect),
      ),
      findsOneWidget,
      reason: 'the sweeping segment is clipped to the track',
    );
    await tester.pump(const Duration(milliseconds: 100));
    final first = x('a');
    expect(x('b'), first, reason: 'both bars read the same clock');
    await tester.pump(const Duration(milliseconds: 400));
    expect(x('a'), isNot(first));
    // Removing the bars removes the last listener: no ticker left running.
    await tester.pumpWidget(const SizedBox());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('BInput: 40 dp minimum, types, no overflow at 2.0x', (
    tester,
  ) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    await _pump(
      tester,
      BInput(
        key: const Key('i'),
        controller: c,
        hintText: 'Search hosts',
        prefixIcon: Icons.search,
      ),
      textScale: 2,
    );
    expect(
      tester.getSize(find.byKey(const Key('i'))).height,
      greaterThanOrEqualTo(AppSize.input),
    );
    await tester.enterText(find.byType(TextField), 'web');
    expect(c.text, 'web');
    expect(tester.takeException(), isNull);
  });

  testWidgets('BEmptyState renders its action at 2.0x', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      SizedBox(
        height: 600,
        child: BEmptyState(
          icon: Icons.dns,
          title: 'No hosts yet',
          text: 'Add a host to connect to it.',
          actionLabel: 'Add host',
          onAction: () => taps++,
        ),
      ),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('emptyAction')));
    expect(taps, 1);
  });

  testWidgets('dialog, sheet and toast open without a blur filter', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    unawaited(
      showBDialog<void>(
        context: ctx,
        builder: (_) =>
            const BDialog(title: Text('Title'), content: Text('Body')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Body'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    Navigator.of(ctx, rootNavigator: true).pop();
    await tester.pumpAndSettle();

    unawaited(
      showBSheet<void>(
        context: ctx,
        builder: (_) => const BSheet(title: 'Sheet', children: [Text('Item')]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Item'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    Navigator.of(ctx, rootNavigator: true).pop();
    await tester.pumpAndSettle();

    showBToast(ctx, 'Saved');
    await tester.pump();
    expect(find.text('Saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BRow exposes selected state and the long-press action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      Column(
        children: [
          BRow(
            key: const Key('r1'),
            title: 'one',
            selected: true,
            onTap: () {},
            onLongPress: () {},
          ),
          BRow(
            key: const Key('r2'),
            title: 'two',
            selectable: true,
            onTap: () {},
            onLongPress: () {},
          ),
        ],
      ),
    );
    final one = tester.getSemantics(find.text('one'));
    expect(
      one,
      isSemantics(
        hasSelectedState: true,
        isSelected: true,
        hasLongPressAction: true,
      ),
    );
    final two = tester.getSemantics(find.text('two'));
    expect(two, isSemantics(hasSelectedState: true, isSelected: false));
    handle.dispose();
  });

  testWidgets('BInput turns autocorrect off for mono and secret fields', (
    tester,
  ) async {
    await _pump(
      tester,
      const Column(
        children: [
          BInput(key: Key('plain')),
          BInput(key: Key('mono'), mono: true),
          BInput(key: Key('secret'), obscureText: true),
        ],
      ),
    );
    TextField f(String k) => tester.widget<TextField>(
      find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField)),
    );
    expect(f('plain').autocorrect, isTrue);
    expect(f('mono').autocorrect, isFalse);
    expect(f('mono').enableSuggestions, isFalse);
    expect(f('secret').enableSuggestions, isFalse);
  });

  testWidgets('BRow exposes selected to semantics', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(tester, BRow(title: 'Row', selected: true, onTap: () {}));
    expect(
      tester.getSemantics(find.text('Row')),
      matchesSemantics(
        label: 'Row',
        isSelected: true,
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    h.dispose();
  });

  testWidgets('BSheet scrolls instead of overflowing when height-capped', (
    tester,
  ) async {
    await _pump(
      tester,
      BSheet(
        title: 'Title',
        children: [for (var i = 0; i < 30; i++) Text('row $i')],
      ),
      size: const Size(360, 200),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('BSheet scrollable:false keeps Flexible children working', (
    tester,
  ) async {
    await _pump(
      tester,
      BSheet(
        scrollable: false,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [for (var i = 0; i < 30; i++) Text('r$i')],
              ),
            ),
          ),
        ],
      ),
      size: const Size(360, 200),
    );
    expect(tester.takeException(), isNull);
  });
}

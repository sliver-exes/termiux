import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/view/vault/save_guard.dart';

Widget _host(Widget child, {double scale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(320, 640),
      textScaler: TextScaler.linear(scale),
    ),
    child: Scaffold(
      body: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  ),
);

void main() {
  const options = {1: 'Password', 2: 'Key', 3: 'Identity'};

  testWidgets('ChoiceSegments is a SegmentedButton at normal scale', (t) async {
    await t.pumpWidget(
      _host(
        ChoiceSegments<int>(options: options, selected: 1, onChanged: (_) {}),
      ),
    );
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
  });

  testWidgets('ChoiceSegments falls back to chips at 2.0 without overflow', (
    t,
  ) async {
    int? picked;
    await t.pumpWidget(
      _host(
        ChoiceSegments<int>(
          options: options,
          selected: 1,
          onChanged: (v) => picked = v,
        ),
        scale: 2,
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    await t.tap(find.text('Key'));
    expect(picked, 2);
  });

  testWidgets('LeaveGuard asks before discarding and blocks while busy', (
    t,
  ) async {
    var busy = false;
    late StateSetter set;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StatefulBuilder(
                    builder: (context, setState) {
                      set = setState;
                      return LeaveGuard(
                        busy: busy,
                        dirty: true,
                        child: const Scaffold(body: Text('editor')),
                      );
                    },
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(find.text('editor'), findsOneWidget);

    set(() => busy = true);
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('editor'), findsOneWidget);

    set(() => busy = false);
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('Discard'));
    await t.pumpAndSettle();
    expect(find.text('editor'), findsNothing);
  });

  testWidgets('dirty SaveGuard editor shows exactly one discard dialog', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const _Editor())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'x');
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });
}

class _Editor extends StatefulWidget {
  const _Editor();

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with SaveGuard<_Editor> {
  @override
  Widget build(BuildContext context) =>
      guardPop(Scaffold(body: TextField(onChanged: (_) => markEdited())));
}

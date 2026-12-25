import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/ui/accent_choice.dart';
import 'package:termiux/ui/theme.dart';
import 'package:termiux/view/lock/app_lock_gate.dart';

class _FakeController extends AppLockController {
  _FakeController({
    bool lockEnabled = true,
    AppLockTimeout lockTimeout = AppLockTimeout.immediately,
    this.available = true,
    this.authResult = true,
  }) {
    enabled = lockEnabled;
    timeout = lockTimeout;
  }

  bool available;
  bool authResult;
  int prompts = 0;

  @override
  Future<void> load() async {
    loaded = true;
    notifyListeners();
  }

  @override
  Future<bool> isAuthAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return authResult;
  }
}

void main() {
  group('shouldLockOnResume', () {
    final t0 = DateTime(2026, 11, 29, 9);

    bool lock(
      AppLockTimeout timeout,
      Duration away, {
      bool enabled = true,
      bool backgrounded = true,
    }) => shouldLockOnResume(
      enabled: enabled,
      backgroundedAt: backgrounded ? t0 : null,
      now: t0.add(away),
      timeout: timeout,
    );

    test('immediately locks on any resume', () {
      expect(lock(AppLockTimeout.immediately, Duration.zero), isTrue);
      expect(
        lock(AppLockTimeout.immediately, const Duration(seconds: 1)),
        isTrue,
      );
    });

    test('1 minute: locks at 1 minute, not before', () {
      expect(
        lock(AppLockTimeout.oneMinute, const Duration(seconds: 59)),
        isFalse,
      );
      expect(
        lock(AppLockTimeout.oneMinute, const Duration(minutes: 1)),
        isTrue,
      );
    });

    test('5 minutes: locks at 5 minutes, not before', () {
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: 4)),
        isFalse,
      );
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: 5)),
        isTrue,
      );
    });

    test('never locks when disabled or not backgrounded', () {
      expect(
        lock(
          AppLockTimeout.immediately,
          const Duration(hours: 1),
          enabled: false,
        ),
        isFalse,
      );
      expect(
        lock(
          AppLockTimeout.immediately,
          const Duration(hours: 1),
          backgrounded: false,
        ),
        isFalse,
      );
    });

    test('a clock that went backwards locks', () {
      expect(
        lock(AppLockTimeout.fiveMinutes, const Duration(minutes: -10)),
        isTrue,
      );
    });

    test('timeout names round trip, unknown falls back to immediately', () {
      for (final v in AppLockTimeout.values) {
        expect(AppLockTimeout.fromName(v.name), v);
      }
      expect(AppLockTimeout.fromName('zzz'), AppLockTimeout.immediately);
      expect(AppLockTimeout.fromName(null), AppLockTimeout.immediately);
    });
  });

  group('AppLockGate', () {
    Widget host(_FakeController c, DateTime Function() clock) => MaterialApp(
      theme: buildAppTheme(
        brightness: Brightness.dark,
        accent: AccentChoice.crimson,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: AppLockGate(
        controller: c,
        clock: clock,
        child: const Scaffold(body: Text('secret content')),
      ),
    );

    testWidgets('cold start locks, unlock reveals the app', (tester) async {
      final c = _FakeController(authResult: false);
      final now = DateTime(2026, 11, 29, 9);
      await tester.pumpWidget(host(c, () => now));
      await tester.pumpAndSettle();
      expect(c.prompts, 1);
      expect(find.text('Termiux is locked'), findsOneWidget);
      expect(find.text('Authentication did not succeed.'), findsOneWidget);

      c.authResult = true;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(find.text('Termiux is locked'), findsNothing);
      expect(find.text('secret content'), findsOneWidget);
    });

    testWidgets('lock disabled shows the app straight away', (tester) async {
      final c = _FakeController(lockEnabled: false);
      await tester.pumpWidget(host(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(c.prompts, 0);
      expect(find.text('Termiux is locked'), findsNothing);
    });

    testWidgets('resume after the timeout locks again, before it does not', (
      tester,
    ) async {
      final c = _FakeController(lockTimeout: AppLockTimeout.oneMinute);
      var now = DateTime(2026, 11, 29, 9);
      await tester.pumpWidget(host(c, () => now));
      await tester.pumpAndSettle();
      expect(find.text('secret content'), findsOneWidget);

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 30));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Termiux is locked'), findsNothing);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 2));
      c.authResult = false;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Termiux is locked'), findsOneWidget);
    });

    testWidgets('no screen lock on the device means nothing to ask', (
      tester,
    ) async {
      final c = _FakeController(available: false);
      await tester.pumpWidget(host(c, DateTime.now));
      await tester.pumpAndSettle();
      expect(c.prompts, 0);
      expect(find.text('secret content'), findsOneWidget);
    });

    testWidgets('locking drops focus from the covered app', (tester) async {
      final c = _FakeController();
      final now = DateTime(2026, 11, 29, 9);
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(
            brightness: Brightness.dark,
            accent: AccentChoice.crimson,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: AppLockGate(
            controller: c,
            clock: () => now,
            child: Scaffold(body: TextField(focusNode: node)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isTrue);

      c.authResult = false;
      final binding = tester.binding;
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(find.text('Termiux is locked'), findsOneWidget);
      expect(node.hasFocus, isFalse);
      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isFalse);
    });
  });

  group('AppLockGate back state', () {
    late List<bool> sent;

    setUp(() => sent = []);

    Future<void> mockPlatform(WidgetTester t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            sent.add(call.arguments as bool);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    Future<GlobalKey<NavigatorState>> app(
      WidgetTester t,
      _FakeController c, {
      Widget home = const Scaffold(body: Text('root')),
    }) async {
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          builder: (context, child) =>
              AppLockGate(controller: c, child: child!),
          home: home,
        ),
      );
      await t.pumpAndSettle();
      return key;
    }

    testWidgets('unlock at the root hands back to the system', (t) async {
      await mockPlatform(t);
      final c = _FakeController(authResult: false);
      await app(t, c);
      expect(sent.last, isTrue); // Locked: forced on.
      c.authResult = true;
      await t.tap(find.text('Unlock'));
      await t.pumpAndSettle();
      expect(find.text('root'), findsOneWidget);
      expect(sent.last, isFalse);
    });

    testWidgets('unlock with a pushed route keeps framework back', (t) async {
      await mockPlatform(t);
      final c = _FakeController(authResult: false);
      final key = await app(t, c);
      unawaited(
        key.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('pushed')),
          ),
        ),
      );
      await t.pumpAndSettle();
      c.authResult = true;
      await t.tap(find.text('Unlock'));
      await t.pumpAndSettle();
      expect(sent.last, isTrue);
    });

    testWidgets('unlock under a blocking PopScope (tab handler) stays true', (
      t,
    ) async {
      await mockPlatform(t);
      final c = _FakeController(authResult: false);
      await app(
        t,
        c,
        home: const PopScope(
          canPop: false,
          child: Scaffold(body: Text('root')),
        ),
      );
      c.authResult = true;
      await t.tap(find.text('Unlock'));
      await t.pumpAndSettle();
      expect(sent.last, isTrue);
    });
  });
}

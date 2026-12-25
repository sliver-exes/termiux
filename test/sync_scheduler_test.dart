import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/sync_scheduler.dart';
import 'package:termiux/testing/fake_rclone.dart';

import 'support/sync_device.dart';

void main() {
  late Directory tmp;
  late FakeRclone rclone;
  late SyncDevice a;
  late SyncScheduler scheduler;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = Directory.systemTemp.createTempSync('termiux_sched_');
    final remote = Directory(p.join(tmp.path, 'remote'))..createSync();
    rclone = FakeRclone(remote);
    a = await SyncDevice.create(
      'a',
      rclone,
      tmp,
      clock: () => 1000000,
      config: const SyncConfig(remote: 'fake', folder: 'sync'),
    );
    await a.engine.createVault('correct horse battery');
  });

  tearDown(() {
    scheduler.stop();
    tmp.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 200 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('a failed sync is retried with a growing delay until it works', () async {
    scheduler = SyncScheduler(
      engine: a.engine,
      store: a.store,
      debounce: const Duration(milliseconds: 10),
      retryBase: const Duration(milliseconds: 40),
      retryMax: const Duration(milliseconds: 160),
    )..start(observeLifecycle: false);
    await until(() => a.engine.state.error == null);

    rclone.offline = true;
    rclone.log.clear();
    await a.host('h1', 'edited offline');
    await until(() => rclone.log.length >= 3);
    expect(rclone.log.length, greaterThanOrEqualTo(3)); // retried, not once
    expect(a.engine.pendingCount, 1);

    rclone.offline = false;
    // The last error is cleared when the run ends, after the push that
    // brought pendingCount to 0.
    await until(
      () => a.engine.pendingCount == 0 && a.engine.state.error == null,
    );
    expect(a.engine.pendingCount, 0);
    expect(a.engine.state.error, isNull);

    // Clean again: no further retries.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final settled = rclone.log.length;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(rclone.log.length, settled);
  });

  test('a resume right after a clean sync does not sync again', () async {
    scheduler = SyncScheduler(
      engine: a.engine,
      store: a.store,
      resumeGap: const Duration(minutes: 5),
    )..start(observeLifecycle: false);
    await until(() => rclone.log.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    rclone.log.clear();

    scheduler.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(rclone.log, isEmpty);
  });
}

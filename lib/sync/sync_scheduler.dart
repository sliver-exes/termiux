import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/vault_sync_engine.dart';

/// When syncs run: app start, app resume, [debounce] after a local change.
/// ("Sync now" is a button.) No background job. Sync errors are recorded in
/// the engine's state, never thrown here.
class SyncScheduler with WidgetsBindingObserver {
  SyncScheduler({
    required this.engine,
    required this.store,
    this.backup,
    this.debounce = const Duration(seconds: 5),
  });

  final VaultSyncEngine engine;
  final RecordStore store;

  /// Checked (and run when due) at start and on resume, after the sync.
  final BackupService? backup;
  final Duration debounce;

  StreamSubscription<RecordChange>? _sub;
  Timer? _timer;
  bool _started = false;

  /// Subscribes and runs the start-up sync.
  void start({bool observeLifecycle = true}) {
    if (_started) {
      return;
    }
    _started = true;
    _sub = store.changes().listen((c) {
      if (!c.fromSync) {
        _timer?.cancel();
        _timer = Timer(debounce, () => _run(checkBackup: false));
      }
    });
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
    }
    _run();
  }

  void stop() {
    _timer?.cancel();
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _run();
    }
  }

  void _run({bool checkBackup = true}) {
    final sync = engine.isConfigured
        ? engine.syncNow().then<void>((_) {}, onError: (Object _) {})
        : Future<void>.value();
    if (checkBackup && backup != null) {
      sync.then<void>((_) => backup!.runIfDue()).then<void>(
        (_) {},
        onError: (Object _) {},
      );
    }
  }
}

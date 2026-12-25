import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/vault_sync_engine.dart';

/// When syncs run: app start, app resume, [debounce] after a local change,
/// and a retry after a failure. ("Sync now" is a button.) No background job.
/// Sync errors are recorded in the engine's state, never thrown here.
///
/// While a sync leaves changes pending or an error behind, it is retried
/// after [retryBase], doubling up to [retryMax]; the delay resets on a clean
/// sync. A resume within [resumeGap] of the last clean sync is ignored, so a
/// permission dialog or share sheet does not cost a sync each time.
class SyncScheduler with WidgetsBindingObserver {
  SyncScheduler({
    required this.engine,
    required this.store,
    this.backup,
    this.debounce = const Duration(seconds: 5),
    this.retryBase = const Duration(seconds: 30),
    this.retryMax = const Duration(minutes: 10),
    this.resumeGap = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final VaultSyncEngine engine;
  final RecordStore store;

  /// Checked (and run when due) at start and on resume, after the sync.
  final BackupService? backup;
  final Duration debounce;
  final Duration retryBase;
  final Duration retryMax;
  final Duration resumeGap;
  final DateTime Function() _clock;

  StreamSubscription<RecordChange>? _sub;
  Timer? _timer;
  Timer? _retry;
  Duration? _retryDelay;
  DateTime? _lastClean;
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
        _timer = Timer(debounce, () => unawaited(_run(checkBackup: false)));
      }
    });
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
    }
    unawaited(_run());
  }

  void stop() {
    _timer?.cancel();
    _retry?.cancel();
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }
    final clean = _lastClean;
    if (clean != null && _clock().difference(clean) < resumeGap) {
      return;
    }
    unawaited(_run());
  }

  Future<void> _run({bool checkBackup = true}) async {
    _retry?.cancel();
    if (engine.isConfigured) {
      try {
        await engine.syncNow();
      } on Object {
        // Recorded in the engine's state.
      }
      final s = engine.state;
      if (s.error == null && s.pending == 0) {
        _lastClean = _clock();
        _retryDelay = null;
      } else if (_started) {
        _armRetry();
      }
    }
    if (checkBackup && backup != null) {
      try {
        await backup!.runIfDue();
      } on Object {
        // Best effort.
      }
    }
  }

  void _armRetry() {
    final next = _retryDelay == null ? retryBase : _retryDelay! * 2;
    final delay = next > retryMax ? retryMax : next;
    _retryDelay = delay;
    _retry = Timer(delay, () => unawaited(_run(checkBackup: false)));
  }
}

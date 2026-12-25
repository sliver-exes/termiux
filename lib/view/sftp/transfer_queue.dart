import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';

enum JobState { queued, running, done, failed, cancelled }

class TransferJob extends ChangeNotifier {
  TransferJob({required this.name, required this.upload, required this.run});

  final String name;
  final bool upload;
  final Stream<SftpProgress> Function(TransferCancel cancel) run;
  final TransferCancel cancel = TransferCancel();
  JobState state = JobState.queued;
  int transferred = 0;
  int total = 0;
  String? error;

  double? get fraction => total <= 0 ? null : (transferred / total).clamp(0, 1);
  bool get active => state == JobState.queued || state == JobState.running;

  static const _minTick = Duration(milliseconds: 100);
  final Stopwatch _tick = Stopwatch();
  Timer? _trailing;

  /// State changes notify at once; progress ticks at most 10 times a second.
  /// A tick that is dropped schedules one trailing notification for the end of
  /// the window, so the newest numbers paint within 100 ms even when no
  /// further tick arrives (a stalled transfer, or the last chunk).
  void _update(void Function() f) {
    final before = state;
    f();
    if (state == before && _tick.isRunning && _tick.elapsed < _minTick) {
      _trailing ??= Timer(_minTick - _tick.elapsed, _flush);
      return;
    }
    _flush();
  }

  void _flush() {
    _trailing?.cancel();
    _trailing = null;
    _tick
      ..reset()
      ..start();
    notifyListeners();
  }

  @override
  void dispose() {
    _trailing?.cancel();
    _trailing = null;
    super.dispose();
  }
}

/// Runs transfers one after another and reports progress.
class TransferQueue extends ChangeNotifier {
  TransferQueue({this.onJobDone});

  /// Called after a job finished successfully (refresh the listing).
  final void Function(TransferJob job)? onJobDone;
  final List<TransferJob> jobs = [];
  bool _running = false;

  /// Finished jobs kept in the list; older ones are dropped when a job is added.
  static const _maxFinished = 50;

  TransferJob add(TransferJob job) {
    _pruneFinished();
    jobs.add(job);
    _watch(job);
    notifyListeners();
    unawaited(_pump());
    return job;
  }

  final Map<TransferJob, VoidCallback> _watchers = {};

  /// The queue (header, counts) only cares about state changes; the row of a
  /// job listens to the job itself for progress.
  void _watch(TransferJob job) {
    var seen = job.state;
    void listener() {
      if (job.state == seen) return;
      seen = job.state;
      notifyListeners();
    }

    _watchers[job] = listener;
    job.addListener(listener);
  }

  @override
  void dispose() {
    for (final j in _watchers.keys.toList()) {
      _unwatch(j);
    }
    super.dispose();
  }

  void _unwatch(TransferJob job) {
    final l = _watchers.remove(job);
    if (l != null) job.removeListener(l);
  }

  void cancel(TransferJob job) {
    job.cancel.cancel();
    if (job.state == JobState.queued) {
      job._update(() => job.state = JobState.cancelled);
    }
  }

  void _pruneFinished() {
    var finished = jobs.where((j) => !j.active).length;
    jobs.removeWhere((j) {
      if (j.active || finished <= _maxFinished) return false;
      finished--;
      _unwatch(j);
      return true;
    });
  }

  void dismiss(TransferJob job) {
    if (job.active) return;
    _unwatch(job);
    jobs.remove(job);
    notifyListeners();
  }

  void clearFinished() {
    jobs.removeWhere((j) {
      if (j.active) return false;
      _unwatch(j);
      return true;
    });
    notifyListeners();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        final next = jobs.where((j) => j.state == JobState.queued).firstOrNull;
        if (next == null) break;
        next._update(() => next.state = JobState.running);
        try {
          await for (final pr in next.run(next.cancel)) {
            next._update(() {
              next.transferred = pr.transferred;
              next.total = pr.total;
            });
          }
          if (next.cancel.isCancelled) {
            next._update(() => next.state = JobState.cancelled);
          } else {
            next._update(() => next.state = JobState.done);
            try {
              onJobDone?.call(next);
            } on Object {
              // A failing refresh must not turn a finished transfer into a failed one.
            }
          }
        } on Object catch (e) {
          next._update(() {
            if (next.cancel.isCancelled) {
              next.state = JobState.cancelled;
            } else {
              next.state = JobState.failed;
              next.error = '$e';
            }
          });
        }
      }
    } finally {
      _running = false;
    }
  }
}
